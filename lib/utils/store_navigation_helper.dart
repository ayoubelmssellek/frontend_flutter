import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/providers/auth_providers.dart';

List<dynamic> _extractBusinesses(dynamic rawData) {
  if (rawData is List) return rawData;
  if (rawData is Map && rawData['data'] is List) {
    return rawData['data'] as List<dynamic>;
  }
  if (rawData is Map && rawData['businesses'] is List) {
    return rawData['businesses'] as List<dynamic>;
  }
  return <dynamic>[];
}

Shop? _findShopById(List<dynamic> businesses, int storeId) {
  for (final entry in businesses) {
    if (entry is Map<String, dynamic> &&
        entry['id']?.toString() == storeId.toString()) {
      return Shop.fromJson(entry);
    }
  }
  return null;
}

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
    // Fast path: use already-fetched businesses from provider cache.
    final cached = ref.read(businessOwnersProvider).valueOrNull;
    if (cached != null && cached['success'] == true) {
      final cachedShop = _findShopById(
        _extractBusinesses(cached['data']),
        storeId,
      );
      if (cachedShop != null) {
        messenger?.hideCurrentSnackBar();
        if (!context.mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => RestaurantProfile(shop: cachedShop, business: null),
          ),
        );
        return;
      }
    }

    // Fallback: fetch from network if cache doesn't have the store.
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.getBusinessOwners();

    if (result['success'] == true) {
      final shop = _findShopById(_extractBusinesses(result['data']), storeId);
      if (shop != null) {
        messenger?.hideCurrentSnackBar();
        if (!context.mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => RestaurantProfile(shop: shop, business: null),
          ),
        );
        return;
      }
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
