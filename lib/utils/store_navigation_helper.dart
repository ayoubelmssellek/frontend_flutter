import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/providers/auth_providers.dart';

String _trWithFallback(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

Future<void> openStoreProfileById({
  required BuildContext context,
  required WidgetRef ref,
  required int storeId,
  bool openPacksSection = false,
  String? initialProductId,
  String? initialPackId,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var loadingShown = false;
  // Avoid flashing "opening store" for fast responses.
  final loadingTimer = Timer(const Duration(milliseconds: 700), () {
    if (!context.mounted) return;
    loadingShown = true;
    messenger?.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
        content: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text('common.opening_store'.tr())),
          ],
        ),
      ),
    );
  });

  try {
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.getBusinessById(storeId);

    if (result['success'] == true && result['data'] is Map<String, dynamic>) {
      final shop = Shop.fromJson(result['data'] as Map<String, dynamic>);

      loadingTimer.cancel();
      if (loadingShown) {
        messenger?.hideCurrentSnackBar();
      }
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RestaurantProfile(
            shop: shop,
            business: null,
            initialSection: openPacksSection ? 1 : 0,
            initialProductId: initialProductId,
            initialPackId: initialPackId,
          ),
        ),
      );
      return;
    }

    loadingTimer.cancel();
    if (loadingShown) {
      messenger?.hideCurrentSnackBar();
    }
    if (!context.mounted) return;
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          _trWithFallback(
            'common.store_not_available_anymore',
            'This store is no longer available.',
          ),
        ),
      ),
    );
    return;
  } catch (_) {
    loadingTimer.cancel();
    if (loadingShown) {
      messenger?.hideCurrentSnackBar();
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('common.could_not_open_store'.tr())));
  }
}
