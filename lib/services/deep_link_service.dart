// lib/services/deep_link_service.dart
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/reel_system/pages/reel_feed_page.dart';
import 'package:food_app/utils/store_navigation_helper.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/services/active_route.dart';
import 'package:food_app/services/analytics_service.dart';

/// Handles HTTPS App/Universal links from:
///                    https://uniqque.app/open
///                    https://uniqque.app/open/reel/{reelId}
///                    https://uniqque.app/open/reels
///                    https://uniqque.app/open/{storeId}
///                    https://uniqque.app/open/{storeId}/offers
///                    https://uniqque.app/open/{storeId}/pack/{packId}
///                    https://uniqque.app/open/{storeId}/product/{productId}
///                    https://uniqque.app/open/promo/{code}
/// Optional query attribution: ?utm_source=&utm_medium=&utm_campaign=&utm_content=&ref=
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
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handle(initial, coldStart: true);
        });
      }
    } catch (_) {}

    // Warm start – app was already running / backgrounded.
    _sub = _appLinks.uriLinkStream.listen(
      (uri) => _handle(uri, coldStart: false),
      onError: (_) {},
    );
  }

  void dispose() => _sub?.cancel();

  Map<String, String?> _attributionParams(Uri uri) {
    String? q(String key) {
      final v = uri.queryParameters[key]?.trim();
      if (v == null || v.isEmpty) return null;
      return v;
    }

    return {
      'utm_source': q('utm_source'),
      'utm_medium': q('utm_medium'),
      'utm_campaign': q('utm_campaign'),
      'utm_content': q('utm_content'),
      'ref': q('ref') ?? q('source'),
    };
  }

  void _trackDeepLink({
    required Uri uri,
    required String linkType,
    required bool coldStart,
    Object? storeId,
    Object? productId,
    Object? packId,
    String? promoCode,
  }) {
    final attr = _attributionParams(uri);
    final path = uri.path.toLowerCase().replaceAll(RegExp(r'/+$'), '');
    AppAnalytics.deepLinkOpen(
      linkType: linkType,
      path: path.isEmpty ? '/' : path,
      storeId: storeId,
      productId: productId,
      packId: packId,
      promoCode: promoCode,
      utmSource: attr['utm_source'],
      utmMedium: attr['utm_medium'],
      utmCampaign: attr['utm_campaign'],
      utmContent: attr['utm_content'],
      ref: attr['ref'],
      coldStart: coldStart,
    );
  }

  Future<void> _handle(Uri uri, {required bool coldStart, int attempt = 0}) async {
    debugPrint('link_trace received $uri coldStart=$coldStart attempt=$attempt');
    final signature = _normalizeUriSignature(uri);
    final now = DateTime.now();

    // App-links may arrive twice on startup (initial link + stream event).
    // Ignore duplicate deliveries of the same link in a short window.
    if (_isHandlingLink && _lastHandledSignature == signature) {
      debugPrint('link_trace duplicate ignored');
      return;
    }
    if (_lastHandledSignature == signature &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(seconds: 3)) {
      return;
    }

    final context = navigatorKey.currentContext;
    if (context == null) {
      debugPrint('link_trace navigator not ready attempt=$attempt');
      if (attempt < 10) {
        Future<void>.delayed(const Duration(milliseconds: 250), () {
          _handle(uri, coldStart: coldStart, attempt: attempt + 1);
        });
      }
      return;
    }

    _isHandlingLink = true;
    _lastHandledSignature = signature;
    _lastHandledAt = now;

    try {

      final isMaintenanceBlocked =
          await AppInitializationService.blockIfMaintenanceMode(
            context,
            ref,
            refreshStatus: true,
          );
      if (isMaintenanceBlocked) {
        debugPrint('link_trace blocked: maintenance');
        return;
      }

      final segs = _extractSegments(uri);
      if (segs.isEmpty) return;

      // All routes start with /open
      if (segs[0] != 'open') return;

      // /open only - just open app, keep current screen
      if (segs.length == 1) {
        _trackDeepLink(
          uri: uri,
          linkType: 'open_app',
          coldStart: coldStart,
        );
        return;
      }

      // /open/promo/{code}
      if (segs.length >= 3 && segs[1] == 'promo') {
        final code = segs[2];
        _trackDeepLink(
          uri: uri,
          linkType: 'promo',
          coldStart: coldStart,
          promoCode: code.trim().toUpperCase(),
        );
        _openPromo(code);
        return;
      }

      // /open/reels  or  /open/reel/{reelId}
      if (segs.length >= 2 && (segs[1] == 'reel' || segs[1] == 'reels')) {
        final reelId = segs.length >= 3 ? int.tryParse(segs[2]) : null;
        _trackDeepLink(
          uri: uri,
          linkType: 'reel',
          coldStart: coldStart,
          productId: reelId,
        );
        _openReel(reelId);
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

        final productId = isProductLink && segs.length >= 4
            ? segs[3]
            : legacyProductId;
        final packId = isPackLink && segs.length >= 4 ? segs[3] : null;

        final linkType = isPackLink
            ? 'pack'
            : (isProductLink || legacyProductId != null)
                ? 'product'
                : openOffers
                    ? 'offers'
                    : 'store';

        _trackDeepLink(
          uri: uri,
          linkType: linkType,
          coldStart: coldStart,
          storeId: storeId,
          productId: productId,
          packId: packId,
        );

        final current = navigatorKey.currentContext;
        if (current == null || !current.mounted) return;
        await openStoreProfileById(
          context: current,
          ref: ref,
          storeId: storeId,
          openPacksSection: isPackLink,
          openOffers: openOffers,
          initialProductId: productId,
          initialPackId: packId,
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

  void _openReel(int? reelId) {
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    final routeId = ActiveRoute.reel(reelId);
    if (!ActiveRoute.tryOpen(routeId)) return;

    AppRouter.pushPage(ReelFeedPage(initialReelId: reelId));
  }

  void _openPromo(String code) {
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    final promoCode = code.trim().toUpperCase();
    if (promoCode.isEmpty) return;
    final routeId = 'promo:$promoCode';
    if (!ActiveRoute.tryOpen(routeId)) return;
    ActiveRoute.enter(routeId);

    final current = navigatorKey.currentContext;
    if (current == null || !current.mounted) {
      ActiveRoute.leave(routeId);
      return;
    }
    showDialog<void>(
      context: current,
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
    ).whenComplete(() => ActiveRoute.leave(routeId));
  }
}
