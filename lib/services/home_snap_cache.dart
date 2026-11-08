import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Last home payload saved on the phone (types + banners).
///
/// "Snapshot" = copy of the last successful API response.
/// Used only to paint home instantly, then API/Redis refresh runs in background.
/// Does not replace server Redis and does not change business rules.
class HomeSnapCache {
  HomeSnapCache._();

  static const businessTypesKey = 'home_snap.business_types';

  static String bannersKey(String languageCode) =>
      'home_snap.banners.${languageCode.toLowerCase()}';

  /// When true, SWR providers skip background individual-endpoint refresh
  /// (used right after a successful GET /home hydrate).
  static bool suppressBackgroundRefresh = false;

  /// In-memory copies so providers can return without awaiting disk.
  static List<dynamic>? businessTypesMemory;

  /// Bumps only when this session writes a server list (including an empty one).
  /// A snapshot loaded from disk at startup stays at 0.
  static int businessTypesEpoch = 0;
  static final Map<String, dynamic> bannersMemoryByLang = {};

  /// Call once at app start (after SharedPreferences is available).
  static Future<void> warm({String languageCode = 'ar'}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final typesRaw = prefs.getString(businessTypesKey);
      if (typesRaw != null && typesRaw.isNotEmpty) {
        final decoded = jsonDecode(typesRaw);
        if (decoded is List) businessTypesMemory = decoded;
      }

      final lang = languageCode.toLowerCase();
      for (final code in {lang, 'ar', 'en', 'fr', 'default'}) {
        final key = bannersKey(code);
        final raw = prefs.getString(key);
        if (raw == null || raw.isEmpty) continue;
        bannersMemoryByLang[code] = jsonDecode(raw);
      }
    } catch (_) {}
  }

  static dynamic bannersMemory(String languageCode) {
    final lang = languageCode.toLowerCase();
    return bannersMemoryByLang[lang] ??
        bannersMemoryByLang['default'] ??
        bannersMemoryByLang['ar'];
  }

  static Future<dynamic> readJson(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) return null;
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeJson(String key, dynamic data) async {
    try {
      if (key == businessTypesKey && data is List) {
        businessTypesMemory = List<dynamic>.from(data);
        businessTypesEpoch++;
      } else if (key.startsWith('home_snap.banners.')) {
        final lang = key.substring('home_snap.banners.'.length);
        bannersMemoryByLang[lang] = data;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(data));
    } catch (_) {}
  }
}
