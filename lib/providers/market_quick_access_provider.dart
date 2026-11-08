import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/market_quick_access_repository.dart';

final marketQuickAccessRepositoryProvider =
    Provider<MarketQuickAccessRepository>(
  (ref) => MarketQuickAccessRepository(),
);

/// Active market quick-access chips (max 4). Server caches 24h; dash writes bust cache.
final marketQuickAccessProvider =
    FutureProvider<List<MarketQuickAccessItem>>((ref) async {
  final result =
      await ref.read(marketQuickAccessRepositoryProvider).fetchQuickAccess();
  if (result['success'] != true || result['data'] is! List) {
    return const [];
  }
  return (result['data'] as List).whereType<MarketQuickAccessItem>().toList();
});
