// lib/services/deep_link_service.dart
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/utils/store_navigation_helper.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';

/// Handles HTTPS App/Universal links from:
///                    https://uniqque.online/open
///                    https://uniqque.online/open/{storeId}
///                    https://uniqque.online/open/{storeId}/offers
///                    https://uniqque.online/open/{storeId}/pack/{packId}
///                    https://uniqque.online/open/{storeId}/product/{productId}
///                    https://uniqque.online/open/promo/{code}
class DeepLinkService {
  final WidgetRef ref;
  final GlobalKey<NavigatorState> navigatorKey;

  DeepLinkService({required this.ref, required this.navigatorKey});

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;
  bool _isHandlingLink = false;
  String? _lastHandledSignature;
  DateTime? _lastHandledAt;

  String _tr(String key, String fallback) {
    try {
      final translation = key.tr();
      return translation == key ? fallback : translation;
    } catch (_) {
      return fallback;
    }
  }

  /// Call once after the app UI is rendered (from _postInitTasks in main.dart).
  Future<void> init() async {
    // Cold start – app was NOT running when the link was tapped.
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) {
        // Defer so the first route is fully pushed before we navigate.
        WidgetsBinding.instance.addPostFrameCallback((_) => _handle(initial));
      }
    } catch (_) {}

    // Warm start – app was already running / backgrounded.
    _sub = _appLinks.uriLinkStream.listen(
      (uri) => _handle(uri),
      onError: (_) {},
    );
  }

  void dispose() => _sub?.cancel();

  Future<void> _handle(Uri uri) async {
    final signature = _normalizeUriSignature(uri);
    final now = DateTime.now();

    // App-links may arrive twice on startup (initial link + stream event).
    // Ignore duplicate deliveries of the same link in a short window.
    if (_isHandlingLink && _lastHandledSignature == signature) {
      return;
    }
    if (_lastHandledSignature == signature &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(seconds: 3)) {
      return;
    }

    _isHandlingLink = true;
    _lastHandledSignature = signature;
    _lastHandledAt = now;

    try {
      final context = navigatorKey.currentContext;
      if (context == null) {
        return;
      }

      final isMaintenanceBlocked =
          await AppInitializationService.blockIfMaintenanceMode(
            context,
            ref,
            refreshStatus: true,
          );
      if (isMaintenanceBlocked) {
        return;
      }

      final segs = _extractSegments(uri);
      if (segs.isEmpty) return;

      // All routes start with /open
      if (segs[0] != 'open') return;

      // /open only - just open app, keep current screen
      if (segs.length == 1) {
        return;
      }

      // /open/promo/{code}
      if (segs.length >= 3 && segs[1] == 'promo') {
        final code = segs[2];
        _openPromo(code);
        return;
      }

      // /open/{storeId} or /open/{storeId}/offers or
      // /open/{storeId}/pack/{packId} or /open/{storeId}/product/{productId}
      if (segs.length >= 2) {
        final storeId = int.tryParse(segs[1]);
        if (storeId == null) return;
        if (!context.mounted) return;

        final third = segs.length >= 3 ? segs[2] : null;
        final isPackLink = third == 'pack';
        final isProductLink = third == 'product';
        final openOffers = third == 'offers';
        // Legacy/dashboard: /open/{storeId}/{productId}
        final legacyProductId =
            third != null &&
                third != 'pack' &&
                third != 'product' &&
                third != 'offers'
            ? third
            : null;

        await openStoreProfileById(
          context: context,
          ref: ref,
          storeId: storeId,
          openPacksSection: isPackLink,
          openOffers: openOffers,
          initialProductId: isProductLink && segs.length >= 4
              ? segs[3]
              : legacyProductId,
          initialPackId: isPackLink && segs.length >= 4 ? segs[3] : null,
        );
        return;
      }
    } finally {
      _isHandlingLink = false;
    }
  }

  List<String> _extractSegments(Uri uri) {
    return uri.pathSegments.where((s) => s.isNotEmpty).toList();
  }

  String _normalizeUriSignature(Uri uri) {
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase().replaceAll(RegExp(r'/+$'), '');
    final query = uri.query.toLowerCase();
    return '$host$path?$query';
  }

  void _openPromo(String code) {
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    final promoCode = code.trim().toUpperCase();
    if (promoCode.isEmpty) return;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(_tr('promo_deeplink.title', 'Promo Code Ready')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _tr(
                  'promo_deeplink.description',
                  'Use this promo code when you create your order to get a discount.',
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4F4F4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  promoCode,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(_tr('promo_deeplink.close', 'Close')),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: promoCode));
                if (!dialogContext.mounted) return;
                Navigator.of(dialogContext).pop();
                final messenger = ScaffoldMessenger.maybeOf(context);
                messenger?.showSnackBar(
                  SnackBar(
                    content: Text(
                      _tr('promo_deeplink.copied', 'Promo code copied'),
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.copy, size: 18),
              label: Text(_tr('promo_deeplink.copy', 'Copy')),
            ),
          ],
        );
      },
    );
  }
}
