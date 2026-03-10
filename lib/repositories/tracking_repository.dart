import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:food_app/config/firebase_database_config.dart';

class DriverTrackingPoint {
  final int driverId;
  final double lat;
  final double lng;
  final int timestamp;

  const DriverTrackingPoint({
    required this.driverId,
    required this.lat,
    required this.lng,
    required this.timestamp,
  });

  factory DriverTrackingPoint.fromJson(Map<dynamic, dynamic> json) {
    return DriverTrackingPoint(
      driverId: _toInt(json['driverId']),
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      timestamp: _toInt(json['timestamp']),
    );
  }

  static int _toInt(dynamic v) {
    if (v is int) return v;
    if (v is String) return int.tryParse(v) ?? 0;
    if (v is double) return v.toInt();
    return 0;
  }

  static double _toDouble(dynamic v) {
    if (v is double) return v;
    if (v is int) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }
}

class TrackingRepository {
  final FirebaseDatabase _database;

  TrackingRepository({FirebaseDatabase? database})
    : _database =
          database ??
          FirebaseDatabase.instanceFor(
            app: Firebase.app(),
            databaseURL: FirebaseDatabaseConfig.databaseUrl,
          );

  DatabaseReference _trackingRef(int orderId) =>
      _database.ref('tracking/$orderId');

  Future<void> updateTracking({
    required int orderId,
    required int driverId,
    required double lat,
    required double lng,
    int? timestamp,
  }) async {
    await _trackingRef(orderId).set({
      'driverId': driverId,
      'lat': lat,
      'lng': lng,
      'timestamp': timestamp ?? DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> clearTracking(int orderId) async {
    await _trackingRef(orderId).remove();
  }

  Future<DriverTrackingPoint?> getLatestTracking(int orderId) async {
    final snapshot = await _trackingRef(orderId).get();
    final data = snapshot.value;
    if (data is Map) {
      return DriverTrackingPoint.fromJson(data);
    }
    return null;
  }

  Stream<DriverTrackingPoint?> listenTracking(int orderId) {
    return _trackingRef(orderId).onValue.map((event) {
      final data = event.snapshot.value;
      if (data is Map) {
        return DriverTrackingPoint.fromJson(data);
      }
      return null;
    });
  }
}
