// lib/services/deep_link_service.dart
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

/// Handles HTTPS App/Universal links from:
///                    https://uniqque.online/open
///                    https://uniqque.online/open/{storeId}
///                    https://uniqque.online/open/{storeId}/offers
///                    https://uniqque.online/open/{storeId}/pack/{packId}
///                    https://uniqque.online/open/promo/{code}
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

    // /open/{storeId} or /open/{storeId}/offers or /open/{storeId}/pack/{packId}
    if (segs.length >= 2) {
      final storeId = int.tryParse(segs[1]);
      if (storeId == null) return;
      if (!context.mounted) return;

      // Check for /pack/{packId}
      final isPackLink = segs.length >= 3 && segs[2] == 'pack';
      final initialPackId = segs.length >= 4 ? segs[3] : null;

      // Check for /offers
      final openOffers = segs.length >= 3 && segs[2] == 'offers';

      await openStoreProfileById(
        context: context,
        ref: ref,
        storeId: storeId,
        openPacksSection: isPackLink,
        initialPackId: initialPackId,
      );
      return;
    }
  }

  List<String> _extractSegments(Uri uri) {
    return uri.pathSegments.where((s) => s.isNotEmpty).toList();
  }

  void _openPromo(String code) {
    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    Navigator.of(context).pushNamed('/cart', arguments: {'promo_code': code});
  }
}
