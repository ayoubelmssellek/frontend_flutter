import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/home/category_details_page.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/pages/restaurant_profile/uniqque_market_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/uniqque_market_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/market_style.dart';

Future<void> openStoreProfileById({
  required BuildContext context,
  required WidgetRef ref,
  required int storeId,
  bool openPacksSection = false,
  bool openOffers = false,
  String? initialProductId,
  String? initialPackId,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var loadingShown = false;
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

    loadingTimer.cancel();
    if (loadingShown) {
      messenger?.hideCurrentSnackBar();
    }

    if (result['success'] == true && result['data'] is Map<String, dynamic>) {
      final shop = Shop.fromJson(result['data'] as Map<String, dynamic>);
      if (!context.mounted) return;
      if (isUniqqueMarketStore(shop)) {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => UniqqueMarketPage(shop: shop)),
        );
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => RestaurantProfile(
            shop: shop,
            business: null,
            initialSection: openPacksSection ? 1 : 0,
            initialOpenOffers: openOffers,
            initialProductId: initialProductId,
            initialPackId: initialPackId,
          ),
        ),
      );
    }
  } catch (_) {
    loadingTimer.cancel();
    if (loadingShown) {
      messenger?.hideCurrentSnackBar();
    }
  }
}

/// Home groceries tile: navigate immediately (like a shop card). Prefetch fills cache.
Future<void> openMarketTypeOrUniqqueMarket({
  required BuildContext context,
  required WidgetRef ref,
  required String typeName,
  required int typeId,
  Color categoryColor = primaryYellow,
}) async {
  if (!isMarketStyleBusinessType(typeName)) {
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategoryDetailsPage(
          categoryName: typeName,
          businessTypeId: typeId,
          categoryColor: categoryColor,
        ),
      ),
    );
    return;
  }

  final args = UniqqueMarketLookupArgs(typeId: typeId, typeName: typeName);
  final shop = ref.read(uniqqueMarketShopProvider(args)).asData?.value;

  if (shop != null) {
    unawaited(ref.read(businessProductsProvider(shop.id.toString()).future));
  } else {
    // Keep warming in background while the page opens.
    unawaited(ref.read(uniqqueMarketShopProvider(args).future));
  }

  if (!context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => UniqqueMarketPage(
        shop: shop,
        typeId: typeId,
        typeName: typeName,
      ),
    ),
  );
}
