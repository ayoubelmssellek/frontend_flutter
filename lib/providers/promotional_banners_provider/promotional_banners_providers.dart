import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/promotional_banners_repository.dart';
import 'package:food_app/services/home_feed_cache.dart';

/// Repository Provider
final promotionalBannersRepositoryProvider = Provider((ref) => PromotionalBannersRepository());

/// Get Promotional Banners Provider with language support
final promotionalBannersProvider = FutureProvider.family<Map<String, dynamic>, String?>((ref, languageCode) async {
  ref.keepAlive(); // ✅ Stays in memory when navigating away - no refetch on return!

  final normalizedLang = (languageCode == null || languageCode.isEmpty)
      ? 'default'
      : languageCode;
  final cacheKey = HomeFeedCache.bannersKey(normalizedLang);
  final cached = await HomeFeedCache.read(
    cacheKey,
    ttl: HomeFeedCache.bannersTtl,
  );
  if (cached != null) {
    return {
      'success': true,
      'data': cached.data,
      'message_key': 'banners.success.fetched',
      'from_cache': true,
      'cache_stale': cached.isStale,
    };
  }
  
  final bannersRepo = ref.read(promotionalBannersRepositoryProvider);
  final result = await bannersRepo.getPromotionalBanners(languageCode: languageCode);
  if (result['success'] == true && result['data'] != null) {
    await HomeFeedCache.write(cacheKey, result['data']);
  }
  return result;
});

/// Function to manually refresh promotional banners
Future<void> refreshPromotionalBanners(WidgetRef ref, {String? languageCode}) async {
  final bannersRepo = ref.read(promotionalBannersRepositoryProvider);
  final result = await bannersRepo.getPromotionalBanners(languageCode: languageCode);
  if (result['success'] == true && result['data'] != null) {
    final normalizedLang = (languageCode == null || languageCode.isEmpty)
        ? 'default'
        : languageCode;
    await HomeFeedCache.write(HomeFeedCache.bannersKey(normalizedLang), result['data']);
  }
  try {
    ref.invalidate(promotionalBannersProvider(languageCode));
  } catch (_) {
    // Widget disposed while banners refresh was in flight.
  }
}