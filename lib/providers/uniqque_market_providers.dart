import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/utils/market_style.dart';

class UniqqueMarketLookupArgs {
  const UniqqueMarketLookupArgs({
    required this.typeId,
    required this.typeName,
  });

  final int typeId;
  final String typeName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UniqqueMarketLookupArgs &&
          typeId == other.typeId &&
          typeName == other.typeName;

  @override
  int get hashCode => Object.hash(typeId, typeName);
}

class MarketHubProductsArgs {
  const MarketHubProductsArgs({
    required this.shopId,
    required this.hubName,
  });

  final String shopId;
  final String hubName;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MarketHubProductsArgs &&
          shopId == other.shopId &&
          hubName == other.hubName;

  @override
  int get hashCode => Object.hash(shopId, hubName);
}

/// Cached Uniqque Market shop for a grocery/supermarket business type.
final uniqqueMarketShopProvider =
    FutureProvider.family<Shop?, UniqqueMarketLookupArgs>((ref, args) async {
  final repo = ref.read(businessRepositoryProvider);

  var page = 1;
  var hasMore = true;
  Shop? best;
  var bestScore = 0;
  while (hasMore && page <= 10) {
    final result = await repo.getOwnersByType(
      typeId: args.typeId,
      page: page,
      perPage: 50,
    );
    if (result['success'] != true || result['data'] is! List) break;
    for (final raw in result['data'] as List) {
      if (raw is! Map) continue;
      final name = raw['business_name']?.toString();
      if (!isUniqqueMarketStoreName(name)) continue;
      final score = uniqqueMarketNameScore(name);
      if (score <= bestScore) continue;
      final map = Map<String, dynamic>.from(raw);
      map['business_type'] ??= args.typeName;
      final shop = Shop.fromJson(map);
      if (shop.id == 0) continue;
      best = shop;
      bestScore = score;
      if (score >= 100) return shop;
    }
    hasMore = result['has_more'] == true;
    page++;
  }
  if (best != null) return best;

  for (final q in ['Uniqque Market', 'uniqque', 'Unique Market']) {
    final searched = await repo.searchBusinesses(query: q, perPage: 30);
    if (searched['success'] != true || searched['data'] is! List) continue;
    for (final raw in searched['data'] as List) {
      if (raw is! Map) continue;
      final name = raw['business_name']?.toString();
      if (!isUniqqueMarketStoreName(name)) continue;
      final score = uniqqueMarketNameScore(name);
      if (score <= bestScore) continue;
      final map = Map<String, dynamic>.from(raw);
      map['business_type'] ??= args.typeName;
      final shop = Shop.fromJson(map);
      if (shop.id == 0) continue;
      best = shop;
      bestScore = score;
    }
  }

  return best;
});

/// Fresh store card by id (`GET /businesses?ids=`) — not the cached owners listing.
/// Use this for Market header/info so dashboard edits show up after refresh.
final marketShopByIdProvider =
    FutureProvider.family<Shop?, int>((ref, shopId) async {
  if (shopId <= 0) return null;
  final repo = ref.read(authRepositoryProvider);
  final result = await repo.getBusinessById(shopId);
  if (result['success'] != true || result['data'] is! Map) {
    return null;
  }
  final shop = Shop.fromJson(
    Map<String, dynamic>.from(result['data'] as Map),
  );
  return shop.id == 0 ? null : shop;
});

/// Hub tiles only (name + image) — what Market open / prefetch needs.
final marketCatalogHubProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((
  ref,
  shopId,
) async {
  final repo = ref.read(authRepositoryProvider);
  final result = await repo.getBusinessCatalogHub(shopId);
  if (result['success'] != true || result['data'] is! List) {
    return const [];
  }
  return (result['data'] as List)
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .where((e) => (e['name']?.toString() ?? '').trim().isNotEmpty)
      .toList();
});

/// Products for one hub department (loaded on category tap).
final marketHubProductsProvider = FutureProvider.family<
    List<Map<String, dynamic>>,
    MarketHubProductsArgs>((ref, args) async {
  final repo = ref.read(authRepositoryProvider);
  final result = await repo.getBusinessCatalogHubProducts(
    businessId: args.shopId,
    hubName: args.hubName,
  );
  if (result['success'] != true || result['data'] is! List) {
    return const [];
  }
  return (result['data'] as List)
      .whereType<Map>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();
});

/// Warm Uniqque Market hub (+ offers) after home — not the full product catalog.
void prefetchUniqqueMarketFromBusinessTypes(
  WidgetRef ref,
  List<dynamic> businessTypes,
) {
  for (final raw in businessTypes) {
    if (raw is! Map) continue;
    final typeName = raw['type_name']?.toString() ?? '';
    final typeId = raw['id'];
    final id = typeId is int ? typeId : int.tryParse(typeId?.toString() ?? '');
    if (id == null || !isMarketStyleBusinessType(typeName)) continue;

    final args = UniqqueMarketLookupArgs(typeId: id, typeName: typeName);
    ref.read(uniqqueMarketShopProvider(args).future).then((shop) {
      if (shop == null) return;
      final shopId = shop.id.toString();
      ref.read(marketCatalogHubProvider(shopId).future);
      ref.read(businessActiveOffersProvider(shopId).future);
    });
  }
}
