import 'package:shared_preferences/shared_preferences.dart';

/// Persists self-declared 18+ confirmation for restricted shop content.
class AgeVerificationStore {
  AgeVerificationStore._();

  static const _prefsKey = 'age_verified_18_v1';
  static bool? _memory;

  static Future<bool> isVerified() async {
    if (_memory != null) return _memory!;
    final prefs = await SharedPreferences.getInstance();
    _memory = prefs.getBool(_prefsKey) ?? false;
    return _memory!;
  }

  static Future<void> markVerified() async {
    _memory = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, true);
  }

  static Future<void> clear() async {
    _memory = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }
}
