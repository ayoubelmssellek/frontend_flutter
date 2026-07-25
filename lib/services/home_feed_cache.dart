import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class CachedJsonPayload {
  final dynamic data;
  final bool isStale;

  const CachedJsonPayload({required this.data, required this.isStale});
}

class HomeFeedCache {
  static const Duration businessTypesTtl = Duration(hours: 6);
  static const Duration subcategoriesTtl = Duration(hours: 6);
  static const Duration bannersTtl = Duration(minutes: 10);
  static const Duration driversTtl = Duration(minutes: 5);

  static const String _businessTypesKey = 'cache.home.business_types';
  static const String _driversKey = 'cache.home.drivers';

  static String bannersKey(String languageCode) =>
      'cache.home.banners.${languageCode.toLowerCase()}';

  static String subcategoriesKey(int typeId, String languageCode) =>
      'cache.catalog.subcategories.$typeId.${languageCode.toLowerCase()}';

  static String get businessTypesKey => _businessTypesKey;
  static String get driversKey => _driversKey;

  static Future<CachedJsonPayload?> read(
    String key, {
    required Duration ttl,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;

      final savedAtMs = decoded['saved_at_ms'];
      final data = decoded['data'];
      if (savedAtMs is! int || data == null) return null;

      final savedAt = DateTime.fromMillisecondsSinceEpoch(savedAtMs);
      final isStale = DateTime.now().difference(savedAt) > ttl;

      return CachedJsonPayload(data: data, isStale: isStale);
    } catch (_) {
      return null;
    }
  }

  static Future<void> write(String key, dynamic data) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode({
      'saved_at_ms': DateTime.now().millisecondsSinceEpoch,
      'data': data,
    });
    await prefs.setString(key, payload);
  }

  static Future<void> clear(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}