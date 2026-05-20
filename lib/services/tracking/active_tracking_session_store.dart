import 'package:shared_preferences/shared_preferences.dart';

/// Persists the active live-tracking session so "Stop" from the notification
/// still updates Firebase after app restarts or Riverpod state is lost.
class ActiveTrackingSessionStore {
  ActiveTrackingSessionStore._();

  static const _orderIdKey = 'active_tracking_order_id';
  static const _driverIdKey = 'active_tracking_driver_id';

  static Future<void> save({
    required int orderId,
    required int driverId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_orderIdKey, orderId);
    await prefs.setInt(_driverIdKey, driverId);
  }

  static Future<({int orderId, int driverId})?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final orderId = prefs.getInt(_orderIdKey);
    final driverId = prefs.getInt(_driverIdKey);
    if (orderId == null || driverId == null) return null;
    return (orderId: orderId, driverId: driverId);
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_orderIdKey);
    await prefs.remove(_driverIdKey);
  }
}
