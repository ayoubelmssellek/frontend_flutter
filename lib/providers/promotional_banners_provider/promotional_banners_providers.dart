import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/promotional_banners_repository.dart';
import 'package:food_app/services/home_bff_coordinator.dart';
import 'package:food_app/services/home_snap_cache.dart';

/// Repository Provider
final promotionalBannersRepositoryProvider =
    Provider((ref) => PromotionalBannersRepository());

/// Get Promotional Banners (SWR: memory snapshot first → no skeleton)
final promotionalBannersProvider =
    FutureProvider.family<Map<String, dynamic>, String?>((ref, languageCode) async {
  ref.keepAlive();

  final normalizedLang = (languageCode == null || languageCode.isEmpty)
      ? 'default'
      : languageCode;
  final cacheKey = HomeSnapCache.bannersKey(normalizedLang);

  final mem = HomeSnapCache.bannersMemory(normalizedLang);
  if (mem != null) {
    if (!HomeSnapCache.suppressBackgroundRefresh &&
        !HomeBffCoordinator.deferSideFetches) {
      unawaited(_refreshBannersSnapshot(ref, languageCode, cacheKey));
    }
    return {
      'success': true,
      'data': mem,
      'message_key': 'banners.success.fetched',
      'from_cache': true,
    };
  }

  final cached = await HomeSnapCache.readJson(cacheKey);
  if (cached != null) {
    HomeSnapCache.bannersMemoryByLang[normalizedLang] = cached;
    if (!HomeSnapCache.suppressBackgroundRefresh &&
        !HomeBffCoordinator.deferSideFetches) {
      unawaited(_refreshBannersSnapshot(ref, languageCode, cacheKey));
    }
    return {
      'success': true,
      'data': cached,
      'message_key': 'banners.success.fetched',
      'from_cache': true,
    };
  }

  if (HomeBffCoordinator.deferSideFetches) {
    return {
      'success': true,
      'data': {'success': true, 'data': <dynamic>[]},
      'message_key': 'banners.success.fetched',
      'from_cache': true,
      'deferred': true,
    };
  }

  final bannersRepo = ref.read(promotionalBannersRepositoryProvider);
  final result =
      await bannersRepo.getPromotionalBanners(languageCode: languageCode);
  if (result['success'] == true && result['data'] != null) {
    await HomeSnapCache.writeJson(cacheKey, result['data']);
  }
  return result;
});

Future<Map<String, dynamic>?> _fetchAndStoreBanners(
  PromotionalBannersRepository bannersRepo, {
  required String? languageCode,
  required String cacheKey,
}) async {
  final fresh =
      await bannersRepo.getPromotionalBanners(languageCode: languageCode);
  if (fresh['success'] != true || fresh['data'] == null) return null;
  await HomeSnapCache.writeJson(cacheKey, fresh['data']);
  return fresh;
}

Future<void> _refreshBannersSnapshot(
  Ref ref,
  String? languageCode,
  String cacheKey,
) async {
  try {
    final fresh = await _fetchAndStoreBanners(
      ref.read(promotionalBannersRepositoryProvider),
      languageCode: languageCode,
      cacheKey: cacheKey,
    );
    if (fresh == null) return;
    final current =
        ref.read(promotionalBannersProvider(languageCode)).valueOrNull;
    if (!_sameJson(current?['data'], fresh['data'])) {
      ref.invalidate(promotionalBannersProvider(languageCode));
    }
  } catch (_) {}
}

bool _sameJson(dynamic a, dynamic b) {
  try {
    return jsonEncode(a) == jsonEncode(b);
  } catch (_) {
    return false;
  }
}

/// Function to manually refresh promotional banners
Future<void> refreshPromotionalBanners(
  WidgetRef ref, {
  String? languageCode,
}) async {
  try {
    final normalizedLang = (languageCode == null || languageCode.isEmpty)
        ? 'default'
        : languageCode;
    final cacheKey = HomeSnapCache.bannersKey(normalizedLang);
    await _fetchAndStoreBanners(
      ref.read(promotionalBannersRepositoryProvider),
      languageCode: languageCode,
      cacheKey: cacheKey,
    );
    ref.invalidate(promotionalBannersProvider(languageCode));
    await ref.read(promotionalBannersProvider(languageCode).future);
  } catch (_) {
    // Widget disposed while banners refresh was in flight.
  }
}
