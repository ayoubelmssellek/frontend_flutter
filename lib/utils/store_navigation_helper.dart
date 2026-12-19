import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/home/category_details_page.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/pages/restaurant_profile/uniqque_market_department_page.dart';
import 'package:food_app/pages/restaurant_profile/uniqque_market_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/uniqque_market_providers.dart';
import 'package:food_app/services/active_route.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/market_style.dart';

/// Open a Uniqque Market department (same as tapping a hub tile in Market).
Future<void> openMarketQuickAccessDepartment({
  required BuildContext context,
  required WidgetRef ref,
  required String hubName,
  int? storeId,
  String? categoryImage,
}) async {
  final name = hubName.trim();
  if (name.isEmpty) return;

  final messenger = ScaffoldMessenger.maybeOf(context);
  var loadingShown = false;
  final loadingTimer = Timer(const Duration(milliseconds: 500), () {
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
    Shop? shop;
    if (storeId != null && storeId > 0) {
      final result =
          await ref.read(authRepositoryProvider).getBusinessById(storeId);
      if (result['success'] == true && result['data'] is Map<String, dynamic>) {
        shop = Shop.fromJson(result['data'] as Map<String, dynamic>);
      }
    }

    if (shop == null) {
      final typesResult = await ref.read(businessTypesProvider.future);
      if (typesResult['success'] == true && typesResult['data'] is List) {
        for (final raw in typesResult['data'] as List) {
          if (raw is! Map) continue;
          final typeName = raw['type_name']?.toString() ?? '';
          final typeId = raw['id'];
          final id =
              typeId is int ? typeId : int.tryParse(typeId?.toString() ?? '');
          if (id == null || !isMarketStyleBusinessType(typeName)) continue;
          final args = UniqqueMarketLookupArgs(typeId: id, typeName: typeName);
          shop = await ref.read(uniqqueMarketShopProvider(args).future);
          if (shop != null) break;
        }
      }
    }

    loadingTimer.cancel();
    if (loadingShown) messenger?.hideCurrentSnackBar();
    if (shop == null || !context.mounted) return;

    final marketShop = shop;
    if (!shopUsesMarketHub(marketShop)) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => RestaurantProfile(
            shop: marketShop,
            business: null,
            initialCategory: name,
          ),
        ),
      );
      return;
    }

    unawaited(
      ref.read(
        marketHubProductsProvider(
          MarketHubProductsArgs(
            shopId: marketShop.id.toString(),
            hubName: name,
          ),
        ).future,
      ),
    );

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UniqqueMarketDepartmentPage(
          shop: marketShop,
          departmentName: name,
          products: const [],
          categoryImage: categoryImage,
        ),
      ),
    );
  } catch (_) {
    loadingTimer.cancel();
    if (loadingShown) messenger?.hideCurrentSnackBar();
  }
}

Future<void> openStoreProfileById({
  required BuildContext context,
  required WidgetRef ref,
  required int storeId,
  bool openPacksSection = false,
  bool openOffers = false,
  String? initialProductId,
  String? initialPackId,
  Map<String, dynamic>? initialProduct,
}) {
  return _openStoreProfile(
    context: context,
    storeId: storeId,
    readRepo: () => ref.read(authRepositoryProvider),
    openPacksSection: openPacksSection,
    openOffers: openOffers,
    initialProductId: initialProductId,
    initialPackId: initialPackId,
    initialProduct: initialProduct,
  );
}

/// Notification taps have a navigator context, not a [WidgetRef].
Future<void> openStoreProfileFromContext({
  required BuildContext context,
  required int storeId,
}) {
  final container = ProviderScope.containerOf(context);
  return _openStoreProfile(
    context: context,
    storeId: storeId,
    readRepo: () => container.read(authRepositoryProvider),
  );
}

Future<void> _openStoreProfile({
  required BuildContext context,
  required int storeId,
  required dynamic Function() readRepo,
  bool openPacksSection = false,
  bool openOffers = false,
  String? initialProductId,
  String? initialPackId,
  Map<String, dynamic>? initialProduct,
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
    final repo = readRepo();
    final result = await repo.getBusinessById(storeId);

    loadingTimer.cancel();
    if (loadingShown) {
      messenger?.hideCurrentSnackBar();
    }

    if (result['success'] == true && result['data'] is Map<String, dynamic>) {
      final shop = Shop.fromJson(result['data'] as Map<String, dynamic>);
      if (!context.mounted) return;
      if (shopUsesMarketHub(shop)) {
        final routeId = ActiveRoute.store(
          storeId: shop.id,
          productId: initialProductId,
        );
        if (!ActiveRoute.tryOpen(routeId)) return;
        if (!context.mounted) {
          ActiveRoute.cancelOpen(routeId);
          return;
        }
        await Navigator.of(context).push(
          MaterialPageRoute(
            settings: RouteSettings(name: routeId),
            builder: (_) => UniqqueMarketPage(
              shop: shop,
              initialProductId: initialProductId,
              initialProduct: initialProduct,
            ),
          ),
        );
        return;
      }
      final routeId = ActiveRoute.store(
        storeId: shop.id,
        productId: initialProductId,
        packId: initialPackId,
        offers: openOffers,
      );
      if (!ActiveRoute.tryOpen(routeId)) return;
      if (!context.mounted) {
        ActiveRoute.cancelOpen(routeId);
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute(
          settings: RouteSettings(name: routeId),
          builder: (_) => RestaurantProfile(
            shop: shop,
            business: null,
            initialSection: openPacksSection ? 1 : 0,
            initialOpenOffers: openOffers,
            initialProductId: initialProductId,
            initialProduct: initialProduct,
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
    // Start both listing APIs before the route pushes so they overlap navigation.
    final lang = context.locale.languageCode;
    unawaited(
      ref
          .read(
            localizedSubcategoriesProvider(
              SubcategoriesByTypeArgs(typeId: typeId, languageCode: lang),
            ).future,
          )
          .catchError((Object _) => <String, dynamic>{}),
    );
    unawaited(
      ref
          .read(ownersByTypeProvider(OwnersByTypeArgs(typeId: typeId)).future)
          .catchError((Object _) => const OwnersBySubcategoryState()),
    );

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
    final shopId = shop.id.toString();
    unawaited(ref.read(marketCatalogHubProvider(shopId).future));
    unawaited(ref.read(businessActiveOffersProvider(shopId).future));
  } else {
    // Keep warming shop + hub while the page opens (not full products).
    unawaited(ref.read(uniqqueMarketShopProvider(args).future).then((resolved) {
      if (resolved == null) return;
      final shopId = resolved.id.toString();
      unawaited(ref.read(marketCatalogHubProvider(shopId).future));
      unawaited(ref.read(businessActiveOffersProvider(shopId).future));
    }));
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
