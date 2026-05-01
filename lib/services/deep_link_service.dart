// lib/services/deep_link_service.dart
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

/// Handles deep links from:
///   Custom scheme :  uniqque://s/{id}
///                    uniqque://s/{id}/offers
///                    uniqque://s/{id}/pack/{packId}
///                    uniqque://promo/{code}
///   HTTPS (App/App Links on device):
///                    https://uniqque.online/s/{id}[/offers|/pack/{packId}]
///                    https://uniqque.online/promo/{code}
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
    debugPrint('[DeepLink] received: $uri');
    final context = navigatorKey.currentContext;
    if (context == null) {
      debugPrint('[DeepLink] no context, dropping');
      return;
    }

    final segs = _extractSegments(uri);
    debugPrint('[DeepLink] parsed segments: $segs');
    if (segs.isEmpty) return;

    // /s/{storeId} or /s/{storeId}/offers or /s/{storeId}/pack/{packId}
    if (segs[0] == 's' && segs.length >= 2) {
      final storeId = int.tryParse(segs[1]);
      if (storeId == null) return;
      if (!context.mounted) return;
      debugPrint('[DeepLink] opening store $storeId');
      await openStoreProfileById(context: context, ref: ref, storeId: storeId);
      return;
    }

    // /promo/{code}
    if (segs[0] == 'promo' && segs.length >= 2) {
      final code = segs[1];
      debugPrint('[DeepLink] opening promo $code');
      _openPromo(code);
      return;
    }
  }

  List<String> _extractSegments(Uri uri) {
    // Custom scheme links like uniqque://s/12/offers put "s" in uri.host.
    if (uri.scheme == 'uniqque') {
      final parts = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (uri.host.isEmpty) return parts;
      return [uri.host, ...parts];
    }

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
