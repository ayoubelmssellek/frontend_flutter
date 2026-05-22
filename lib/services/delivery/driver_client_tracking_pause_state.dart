import 'package:shared_preferences/shared_preferences.dart';

/// True when live tracking was paused while an order was active.
class DriverClientTrackingPauseState {
  DriverClientTrackingPauseState._();

  static const _key = 'driver_client_tracking_paused_by_user';

  static Future<bool> isPausedByUser() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  static Future<void> markPausedByUser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }

  static Future<void> clearPausedByUser() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
