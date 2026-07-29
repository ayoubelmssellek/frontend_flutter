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

/// Warm Uniqque Market (+ products) as soon as home types are known.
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
      // Ignore result — just warm the products cache for instant open.
      ref.read(businessProductsProvider(shop.id.toString()).future);
      ref.read(businessActiveOffersProvider(shop.id.toString()).future);
    });
  }
}
