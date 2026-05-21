import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:food_app/config/firebase_database_config.dart';

class TrackingPermissionDeniedException implements Exception {
  final int orderId;
  final String operation;
  final String? message;

  const TrackingPermissionDeniedException({
    required this.orderId,
    required this.operation,
    this.message,
  });

  @override
  String toString() {
    return '[TrackingRepository] $operation denied for tracking/$orderId: '
        '${message ?? 'Permission denied'}';
  }
}

class DriverTrackingPoint {
  static const String statusActive = 'active';
  static const String statusStoppedByDriver = 'stopped_by_driver';
  static const String statusDriverOnAnotherDelivery =
      'driver_on_another_delivery';

  final int driverId;
  final double lat;
  final double lng;
  final int timestamp;
  final String status;
  final bool sharing;
  final bool stoppedByDriver;
  final int? stoppedAt;

  const DriverTrackingPoint({
    required this.driverId,
    required this.lat,
    required this.lng,
    required this.timestamp,
    this.status = statusActive,
    this.sharing = true,
    this.stoppedByDriver = false,
    this.stoppedAt,
  });

  bool get isActivelySharing => sharing && !stoppedByDriver;
  bool get driverOnAnotherDelivery => status == statusDriverOnAnotherDelivery;

  factory DriverTrackingPoint.fromJson(Map<dynamic, dynamic> json) {
    final status = json['status']?.toString() ?? statusActive;
    return DriverTrackingPoint(
      driverId: _toInt(json['driverId']),
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      timestamp: _toInt(json['timestamp']),
      status: status,
      sharing: _toBool(json['sharing'], fallback: status == statusActive),
      stoppedByDriver:
          _toBool(json['stoppedByDriver']) || status == statusStoppedByDriver,
      stoppedAt: json['stoppedAt'] != null ? _toInt(json['stoppedAt']) : null,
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

  static bool _toBool(dynamic v, {bool fallback = false}) {
    if (v is bool) return v;
    if (v is int) return v != 0;
    if (v is String) {
      final lower = v.toLowerCase();
      if (lower == 'true' || lower == '1') return true;
      if (lower == 'false' || lower == '0') return false;
    }
    return fallback;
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

  Never _logAndRethrowFirebaseError(
    String operation,
    int orderId,
    FirebaseException e,
  ) {
    if (e.code == 'permission-denied') {
      throw TrackingPermissionDeniedException(
        orderId: orderId,
        operation: operation,
        message: e.message,
      );
    }
    throw e;
  }

  Future<void> updateTracking({
    required int orderId,
    required int driverId,
    required double lat,
    required double lng,
    int? timestamp,
  }) async {
    final ts = timestamp ?? DateTime.now().millisecondsSinceEpoch;
    try {
      await _trackingRef(orderId).set({
        'driverId': driverId,
        'lat': lat,
        'lng': lng,
        'timestamp': ts,
        'status': DriverTrackingPoint.statusActive,
        'sharing': true,
        'stoppedByDriver': false,
      });
    } on FirebaseException catch (e) {
      _logAndRethrowFirebaseError('updateTracking', orderId, e);
    }
  }

  /// Driver tapped "Stop tracking" — client sees a clear stopped message.
  Future<void> markTrackingStoppedByDriver({
    required int orderId,
    required int driverId,
    required double lat,
    required double lng,
  }) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    try {
      await _trackingRef(orderId).set({
        'driverId': driverId,
        'lat': lat,
        'lng': lng,
        'timestamp': ts,
        'status': DriverTrackingPoint.statusStoppedByDriver,
        'sharing': false,
        'stoppedByDriver': true,
        'stoppedAt': ts,
      });
    } on FirebaseException catch (e) {
      _logAndRethrowFirebaseError('markTrackingStoppedByDriver', orderId, e);
    }
  }

  /// Driver switched live sharing to another order. Keep this node briefly so
  /// clients listening to the previous order see an accurate state.
  Future<void> markDriverOnAnotherDelivery({
    required int orderId,
    required int driverId,
    required double lat,
    required double lng,
  }) async {
    final ts = DateTime.now().millisecondsSinceEpoch;
    try {
      await _trackingRef(orderId).set({
        'driverId': driverId,
        'lat': lat,
        'lng': lng,
        'timestamp': ts,
        'status': DriverTrackingPoint.statusDriverOnAnotherDelivery,
        'sharing': false,
        'stoppedByDriver': false,
        'unavailableAt': ts,
      });
    } on FirebaseException catch (e) {
      _logAndRethrowFirebaseError('markDriverOnAnotherDelivery', orderId, e);
    }
  }

  Future<void> clearTracking(int orderId) async {
    try {
      await _trackingRef(orderId).remove();
    } on FirebaseException catch (e) {
      _logAndRethrowFirebaseError('clearTracking', orderId, e);
    }
  }

  Future<DriverTrackingPoint?> getLatestTracking(int orderId) async {
    try {
      final snapshot = await _trackingRef(orderId).get();
      final data = snapshot.value;
      if (data is Map) {
        return DriverTrackingPoint.fromJson(data);
      }
      return null;
    } on FirebaseException catch (e) {
      _logAndRethrowFirebaseError('getLatestTracking', orderId, e);
    }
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
