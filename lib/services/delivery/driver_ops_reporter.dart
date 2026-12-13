import 'package:food_app/core/api_client.dart';

/// Records a location hide and the moment the driver reaches the client.
/// Failures stay silent so live tracking keeps its current path.
class DriverOpsReporter {
  DriverOpsReporter._();

  static final Set<int> _arrivedKeys = <int>{};
  static DateTime? _lastArrivalTry;
  static int? _lastArrivalKey;

  static Future<void> hide({required String reason, int? trackingKey}) async {
    try {
      await ApiClient.dio.post('/delivery-driver/location-hide', data: {
        'action': 'start',
        'reason': reason,
        if (trackingKey != null) 'tracking_key': trackingKey,
      });
    } catch (_) {}
  }

  static Future<void> showAgain() async {
    try {
      await ApiClient.dio.post('/delivery-driver/location-hide', data: {
        'action': 'end',
      });
    } catch (_) {}
  }

  static Future<void> maybeArrived({
    required int trackingKey,
    required double lat,
    required double lng,
  }) async {
    if (_arrivedKeys.contains(trackingKey)) return;
    final now = DateTime.now();
    if (_lastArrivalKey == trackingKey &&
        _lastArrivalTry != null &&
        now.difference(_lastArrivalTry!) < const Duration(seconds: 20)) {
      return;
    }
    _lastArrivalKey = trackingKey;
    _lastArrivalTry = now;
    try {
      final response = await ApiClient.dio.post(
        '/delivery-driver/client-arrived',
        data: {'tracking_key': trackingKey, 'lat': lat, 'lng': lng},
      );
      final data = response.data;
      if (data is Map && data['arrived'] == true) {
        _arrivedKeys.add(trackingKey);
      }
    } catch (_) {}
  }
}
