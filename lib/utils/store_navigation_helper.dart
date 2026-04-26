import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/providers/auth_providers.dart';

Future<void> openStoreProfileById({
  required BuildContext context,
  required WidgetRef ref,
  required int storeId,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  // Show immediate feedback so users understand navigation is in progress.
  messenger?.showSnackBar(
    SnackBar(
      duration: Duration(seconds: 20),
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

  try {
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.getBusinessById(storeId);

    if (result['success'] == true && result['data'] is Map<String, dynamic>) {
      final shop = Shop.fromJson(result['data'] as Map<String, dynamic>);

      messenger?.hideCurrentSnackBar();
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RestaurantProfile(shop: shop, business: null),
        ),
      );
      return;
    }

    messenger?.hideCurrentSnackBar();
    if (!context.mounted) return;
    return;
  } catch (_) {
    messenger?.hideCurrentSnackBar();
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('common.could_not_open_store'.tr())));
  }
}
