import 'dart:async';
import 'dart:io' show Platform;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../repositories/tracking_repository.dart';
import '../services/location/location_permission_handler.dart';
import '../services/tracking/tracking_foreground_service.dart';

final trackingRepositoryProvider = Provider<TrackingRepository>((ref) {
  return TrackingRepository();
});

final trackingControllerProvider =
    StateNotifierProvider<TrackingController, Set<int>>((ref) {
      return TrackingController(ref.read(trackingRepositoryProvider));
    });

class TrackingController extends StateNotifier<Set<int>> {
  TrackingController(this._repository) : super(<int>{}) {
    _initLocationServiceWatcher();
  }

  final TrackingRepository _repository;
  final StreamController<Position> _positionController =
      StreamController<Position>.broadcast();
  StreamSubscription<Position>? _sharedPositionSub;
  StreamSubscription<ServiceStatus>? _serviceStatusSubscription;
  Timer? _iosFallbackPoller;

  int? _activeOrderId;
  int? _activeDriverId;
  bool _androidUsesCustomForeground = false;

  final Map<int, _TrackedPoint> _lastSentPointByOrder = {};
  final Map<int, DateTime> _lastSentAtByOrder = {};
  final Map<int, DateTime> _lastStreamEventAtByOrder = {};
  final Set<int> _writeDeniedOrders = <int>{};

  static const Duration _fastWriteInterval = Duration(seconds: 5);
  static const double _fastWriteDistanceMeters = 12;
  static const Duration _normalWriteInterval = Duration(seconds: 8);
  static const double _normalWriteDistanceMeters = 20;
  static const Duration _idleWriteInterval = Duration(seconds: 15);
  static const double _idleWriteDistanceMeters = 35;
  static const double _idleSpeedMps = 1.0;
  static const double _normalSpeedMps = 6.0;
  static const Duration _streamStaleThreshold = Duration(seconds: 12);

  Stream<Position> get positionUpdates => _positionController.stream;

  bool isTrackingOrder(int orderId) =>
      _activeOrderId == orderId && _sharedPositionSub != null;

  Stream<DriverTrackingPoint?> trackingStreamForOrder(int orderId) {
    return _repository.listenTracking(orderId);
  }

  void _initLocationServiceWatcher() {
    try {
      _serviceStatusSubscription = Geolocator.getServiceStatusStream().listen(
        (status) {
          if (status == ServiceStatus.disabled && state.isNotEmpty) {
            unawaited(stopAllTracking(clearRemote: true));
          }
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  Future<bool> startTrackingForOrder({
    required int orderId,
    required int driverId,
  }) async {
    if (_writeDeniedOrders.contains(orderId)) {
      return false;
    }

    final hasAccess = await _ensureLocationAccess();
    if (!hasAccess) return false;

    _activeOrderId = orderId;
    _activeDriverId = driverId;

    if (_sharedPositionSub != null) {
      await _pushPositionToFirebase(orderId, driverId);
      state = {orderId};
      return true;
    }

    await _startAndroidForegroundNotification();

    try {
      final initial = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final now = DateTime.now();
      await _repository.updateTracking(
        orderId: orderId,
        driverId: driverId,
        lat: initial.latitude,
        lng: initial.longitude,
      );
      _markSent(orderId, initial.latitude, initial.longitude, now);
    } on TrackingPermissionDeniedException catch (_) {
      _writeDeniedOrders.add(orderId);
      _activeOrderId = null;
      _activeDriverId = null;
      return false;
    } catch (_) {
      _activeOrderId = null;
      _activeDriverId = null;
      await TrackingForegroundService.stop();
      _androidUsesCustomForeground = false;
      return false;
    }

    await _startSharedPositionStream();
    if (_sharedPositionSub == null) {
      _activeOrderId = null;
      _activeDriverId = null;
      return false;
    }

    state = {orderId};
    return true;
  }

  /// Stops this delivery session only; keeps disclosure consent for next order.
  Future<void> stopAllTrackingByUser({bool clearRemote = true}) async {
    await stopAllTracking(clearRemote: clearRemote);
  }

  Future<bool> switchActiveTrackingToOrder({
    required int orderId,
    required int driverId,
    bool clearRemoteForOthers = true,
  }) async {
    final trackedOrderIds = state.toList(growable: false);
    for (final trackedOrderId in trackedOrderIds) {
      if (trackedOrderId == orderId) continue;
      if (clearRemoteForOthers) {
        try {
          await _repository.clearTracking(trackedOrderId);
        } catch (_) {}
      }
    }

    return startTrackingForOrder(orderId: orderId, driverId: driverId);
  }

  Future<void> _startSharedPositionStream() async {
    if (_sharedPositionSub != null) return;

    final stream = Geolocator.getPositionStream(
      locationSettings: _buildLiveTrackingSettings(),
    );

    _sharedPositionSub = stream.listen(
      (pos) => unawaited(_onPosition(pos)),
      onError: (_) {},
      onDone: () => unawaited(_tearDownPositionStream(clearRemote: false)),
    );

    if (Platform.isIOS) {
      _iosFallbackPoller?.cancel();
      _iosFallbackPoller = Timer.periodic(const Duration(seconds: 5), (
        timer,
      ) async {
        if (_sharedPositionSub == null) {
          timer.cancel();
          return;
        }

        final orderId = _activeOrderId;
        final driverId = _activeDriverId;
        if (orderId == null || driverId == null) return;

        final lastStreamAt = _lastStreamEventAtByOrder[orderId];
        if (lastStreamAt != null &&
            DateTime.now().difference(lastStreamAt) < _streamStaleThreshold) {
          return;
        }

        try {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 8),
            ),
          );
          await _onPosition(pos);
        } catch (_) {}
      });
    }
  }

  Future<void> _onPosition(Position pos) async {
    final orderId = _activeOrderId;
    final driverId = _activeDriverId;
    if (orderId == null || driverId == null) return;

    final now = DateTime.now();
    _lastStreamEventAtByOrder[orderId] = now;

    if (!_positionController.isClosed) {
      _positionController.add(pos);
    }

    if (!_shouldSendUpdate(orderId, pos, now)) {
      return;
    }

    try {
      await _repository.updateTracking(
        orderId: orderId,
        driverId: driverId,
        lat: pos.latitude,
        lng: pos.longitude,
      );
      _markSent(orderId, pos.latitude, pos.longitude, now);
    } on TrackingPermissionDeniedException catch (_) {
      _writeDeniedOrders.add(orderId);
      unawaited(stopAllTracking(clearRemote: false));
    } catch (_) {}
  }

  Future<void> _pushPositionToFirebase(int orderId, int driverId) async {
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      final now = DateTime.now();
      await _repository.updateTracking(
        orderId: orderId,
        driverId: driverId,
        lat: pos.latitude,
        lng: pos.longitude,
      );
      _markSent(orderId, pos.latitude, pos.longitude, now);
      if (!_positionController.isClosed) {
        _positionController.add(pos);
      }
    } catch (_) {}
  }

  LocationSettings _buildLiveTrackingSettings() {
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
      );
    }

    // Custom FGS notification when available; otherwise Geolocator shows its own.
    return AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: _androidUsesCustomForeground
          ? null
          : ForegroundNotificationConfig(
              notificationTitle: _tr(
                'tracking.notification_title',
                'Driver tracking active',
              ),
              notificationText: _tr(
                'tracking.notification_text',
                'Sharing live location for delivery',
              ),
              notificationIcon: const AndroidResource(
                name: 'ic_notification',
                defType: 'drawable',
              ),
              enableWakeLock: true,
              setOngoing: true,
            ),
    );
  }

  Future<void> _startAndroidForegroundNotification() async {
    if (!Platform.isAndroid) return;

    await _ensureNotificationPermission();

    _androidUsesCustomForeground = await TrackingForegroundService.start(
      title: _tr('tracking.notification_title', 'Driver tracking active'),
      text: _tr(
        'tracking.notification_text',
        'Sharing live location for delivery',
      ),
      stopLabel: _tr('tracking.notification_stop', 'Stop tracking'),
    );
  }

  Future<void> _ensureNotificationPermission() async {
    if (!Platform.isAndroid) return;
    if (await ph.Permission.notification.isGranted) return;
    await ph.Permission.notification.request();
  }

  Future<void> stopTrackingForOrder(
    int orderId, {
    bool clearRemote = false,
  }) async {
    if (clearRemote) {
      try {
        await _repository.clearTracking(orderId);
      } on TrackingPermissionDeniedException {
        _writeDeniedOrders.add(orderId);
      } catch (_) {}
    }

    _lastSentPointByOrder.remove(orderId);
    _lastSentAtByOrder.remove(orderId);
    _lastStreamEventAtByOrder.remove(orderId);

    final next = {...state}..remove(orderId);
    state = next;

    if (_activeOrderId == orderId) {
      await _tearDownPositionStream(clearRemote: false);
    }
  }

  Future<void> stopAllTracking({bool clearRemote = false}) async {
    final trackedOrderIds = state.toList(growable: false);
    for (final orderId in trackedOrderIds) {
      if (clearRemote) {
        try {
          await _repository.clearTracking(orderId);
        } on TrackingPermissionDeniedException {
          _writeDeniedOrders.add(orderId);
        } catch (_) {}
      }
    }

    _lastSentPointByOrder.clear();
    _lastSentAtByOrder.clear();
    _lastStreamEventAtByOrder.clear();

    state = <int>{};
    await _tearDownPositionStream(clearRemote: false);
  }

  Future<void> _tearDownPositionStream({required bool clearRemote}) async {
    _activeOrderId = null;
    _activeDriverId = null;

    _iosFallbackPoller?.cancel();
    _iosFallbackPoller = null;

    final sub = _sharedPositionSub;
    _sharedPositionSub = null;
    if (sub != null) {
      await sub.cancel();
    }

    await TrackingForegroundService.stop();
    _androidUsesCustomForeground = false;

    if (clearRemote && state.isNotEmpty) {
      for (final orderId in state) {
        try {
          await _repository.clearTracking(orderId);
        } catch (_) {}
      }
    }
  }

  bool _shouldSendUpdate(int orderId, Position pos, DateTime now) {
    final lastSentAt = _lastSentAtByOrder[orderId];
    final lastPoint = _lastSentPointByOrder[orderId];

    if (lastSentAt == null || lastPoint == null) {
      return true;
    }

    final policy = _resolvePolicy(pos);

    final elapsed = now.difference(lastSentAt);
    final movedMeters = Geolocator.distanceBetween(
      lastPoint.lat,
      lastPoint.lng,
      pos.latitude,
      pos.longitude,
    );

    return elapsed >= policy.minInterval || movedMeters >= policy.minDistance;
  }

  _TrackingPolicy _resolvePolicy(Position pos) {
    final speed = pos.speed.isNaN ? 0.0 : pos.speed;

    if (speed <= _idleSpeedMps) {
      return const _TrackingPolicy(
        minInterval: _idleWriteInterval,
        minDistance: _idleWriteDistanceMeters,
      );
    }

    if (speed <= _normalSpeedMps) {
      return const _TrackingPolicy(
        minInterval: _normalWriteInterval,
        minDistance: _normalWriteDistanceMeters,
      );
    }

    return const _TrackingPolicy(
      minInterval: _fastWriteInterval,
      minDistance: _fastWriteDistanceMeters,
    );
  }

  void _markSent(int orderId, double lat, double lng, DateTime at) {
    _lastSentPointByOrder[orderId] = _TrackedPoint(lat: lat, lng: lng);
    _lastSentAtByOrder[orderId] = at;
  }

  Future<bool> _ensureLocationAccess() async {
    return LocationPermissionHandler().ensureDriverTrackingLocationAccess();
  }

  String _tr(String key, String fallback) {
    try {
      final value = key.tr();
      return value == key ? fallback : value;
    } catch (_) {
      return fallback;
    }
  }

  @override
  void dispose() {
    _serviceStatusSubscription?.cancel();
    _serviceStatusSubscription = null;
    unawaited(_tearDownPositionStream(clearRemote: false));
    unawaited(_positionController.close());
    super.dispose();
  }
}

class _TrackedPoint {
  final double lat;
  final double lng;

  const _TrackedPoint({required this.lat, required this.lng});
}

class _TrackingPolicy {
  final Duration minInterval;
  final double minDistance;

  const _TrackingPolicy({required this.minInterval, required this.minDistance});
}
