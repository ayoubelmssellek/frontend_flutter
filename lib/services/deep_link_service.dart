// lib/services/deep_link_service.dart
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

/// Handles HTTPS App/Universal links from:
///                    https://website-redirect-inky.vercel.app/s/{id}[/offers|/pack/{packId}]
///                    https://website-redirect-inky.vercel.app/promo/{code}
///                    https://website-redirect-inky.vercel.app/open
class DeepLinkService {
  final WidgetRef ref;
  final GlobalKey<NavigatorState> navigatorKey;

  DeepLinkService({required this.ref, required this.navigatorKey});

  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;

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
    final context = navigatorKey.currentContext;
    if (context == null) {
      return;
    }

    final segs = _extractSegments(uri);
    if (segs.isEmpty) return;

    // /s/{storeId} or /s/{storeId}/offers or /s/{storeId}/pack/{packId}
    if (segs[0] == 's' && segs.length >= 2) {
      final storeId = int.tryParse(segs[1]);
      if (storeId == null) return;
      if (!context.mounted) return;
      final isPackLink = segs.length >= 3 && segs[2] == 'pack';
      final initialPackId = segs.length >= 4 ? segs[3] : null;
      await openStoreProfileById(
        context: context,
        ref: ref,
        storeId: storeId,
        openPacksSection: isPackLink,
        initialPackId: initialPackId,
      );
      return;
    }

    // /promo/{code}
    if (segs[0] == 'promo' && segs.length >= 2) {
      final code = segs[1];
      _openPromo(code);
      return;
    }

    // /open => open app only, keep current/home screen.
    if (segs[0] == 'open') {
      return;
    }
  }

  List<String> _extractSegments(Uri uri) {
    return uri.pathSegments.where((s) => s.isNotEmpty).toList();
  }

  void _openPromo(String code) {
    // Navigate to cart page with promo code pre-filled.
    // Adjust route name to whatever your cart/checkout route is called.
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    Navigator.of(context).pushNamed('/cart', arguments: {'promo_code': code});
  }
}
