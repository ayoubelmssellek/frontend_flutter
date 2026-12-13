import 'dart:async';
import 'dart:io' show Platform;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../repositories/tracking_repository.dart';
import 'delivery_providers.dart';
import '../services/delivery/driver_client_tracking_pause_state.dart';
import '../services/delivery/driver_live_tracking_preferences.dart';
import '../services/delivery/driver_ops_reporter.dart';
import '../services/location/location_permission_handler.dart';

import '../services/tracking/active_tracking_session_store.dart';
import '../services/tracking/tracking_cleanup_scheduler.dart';
import '../services/tracking/tracking_foreground_service.dart';

final trackingRepositoryProvider = Provider<TrackingRepository>((ref) {
  return TrackingRepository();
});

final trackingControllerProvider =
    StateNotifierProvider<TrackingController, Set<int>>((ref) {
      return TrackingController(ref.read(trackingRepositoryProvider), ref);
    });

class TrackingController extends StateNotifier<Set<int>> {
  TrackingController(this._repository, this._ref) : super(<int>{}) {
    TrackingCleanupScheduler.attach(_repository);
    _initLocationServiceWatcher();
  }

  final TrackingRepository _repository;
  final Ref _ref;
  final StreamController<Position> _positionController =
      StreamController<Position>.broadcast();
  StreamSubscription<Position>? _sharedPositionSub;
  StreamSubscription<ServiceStatus>? _serviceStatusSubscription;
  Timer? _iosFallbackPoller;
  Timer? _notificationStopWatcher;
  bool _handlingNotificationStop = false;
  /// Blocks GPS→Firebase writes while a user/notification stop is in progress.
  bool _sharingStopped = false;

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

  bool hasActiveOrder(int orderId) => _activeOrderId == orderId;

  bool isUsingCustomForegroundForOrder(int orderId) =>
      _activeOrderId == orderId && _androidUsesCustomForeground;

  Stream<DriverTrackingPoint?> trackingStreamForOrder(int orderId) {
    return _repository.listenTracking(orderId);
  }

  void _initLocationServiceWatcher() {
    try {
      _serviceStatusSubscription = Geolocator.getServiceStatusStream().listen((
        status,
      ) {
        if (status == ServiceStatus.disabled &&
            (state.isNotEmpty || _activeOrderId != null)) {
          unawaited(
            pauseTrackingTemporarily(
              clearRemote: true,
              privacyReason: 'gps_off',
            ),
          );
        } else if (status == ServiceStatus.enabled &&
            _ref.read(deliveryManStatusProvider) == DeliveryManStatus.online) {
          unawaited(resumeActiveSession());
        }
      }, onError: (_) {});
    } catch (_) {}
  }

  Future<bool> startTrackingForOrder({
    required int orderId,
    required int driverId,
  }) async {
    if (_writeDeniedOrders.contains(orderId)) {
      return false;
    }

    if (!await DriverLiveTrackingPreferences.canShareWithClient()) {
      return false;
    }

    final hasAccess = await _ensureLocationAccess();
    if (!hasAccess) return false;

    _sharingStopped = false;
    _activeOrderId = orderId;
    _activeDriverId = driverId;
    await TrackingCleanupScheduler.cancel(orderId);
    await ActiveTrackingSessionStore.save(orderId: orderId, driverId: driverId);

    if (_sharedPositionSub != null) {
      if (Platform.isIOS) {
        await _startTrackingSystemNotification();
      }
      await _pushPositionToFirebase(orderId, driverId);
      state = {orderId};
      _startNotificationStopWatcher();
      _noteClientCanSeeLocation();
      return true;
    }

    try {
      await _startTrackingSystemNotification();
    } catch (_) {
      _androidUsesCustomForeground = false;
    }

    try {
      final initial = await _resolveTrackingPosition();
      final now = DateTime.now();
      await _repository.updateTracking(
        orderId: orderId,
        driverId: driverId,
        lat: initial.latitude,
        lng: initial.longitude,
      );
      _markSent(orderId, initial.latitude, initial.longitude, now);
      unawaited(
        DriverOpsReporter.maybeArrived(
          trackingKey: orderId,
          lat: initial.latitude,
          lng: initial.longitude,
        ),
      );
    } on TrackingPermissionDeniedException catch (_) {
      _writeDeniedOrders.add(orderId);
      _activeOrderId = null;
      _activeDriverId = null;
      await ActiveTrackingSessionStore.clear();
      return false;
    } catch (_) {
      _activeOrderId = null;
      _activeDriverId = null;
      await ActiveTrackingSessionStore.clear();
      await TrackingForegroundService.stop();
      _androidUsesCustomForeground = false;
      return false;
    }

    await _startSharedPositionStream();
    if (_sharedPositionSub == null) {
      _activeOrderId = null;
      _activeDriverId = null;
      await ActiveTrackingSessionStore.clear();
      return false;
    }

    state = {orderId};
    _startNotificationStopWatcher();
    _noteClientCanSeeLocation();
    return true;
  }

  /// Stops this delivery session only; keeps disclosure consent for next order.
  Future<void> stopAllTrackingByUser({bool clearRemote = true}) async {
    await stopAllTracking(
      clearRemote: clearRemote,
      stoppedByDriver: clearRemote,
      markPausedForReminder: true,
    );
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
        await _markOrderAsDriverOnAnotherDelivery(
          orderId: trackedOrderId,
          driverId: driverId,
        );
      }
      _lastSentPointByOrder.remove(trackedOrderId);
      _lastSentAtByOrder.remove(trackedOrderId);
      _lastStreamEventAtByOrder.remove(trackedOrderId);
    }

    return startTrackingForOrder(orderId: orderId, driverId: driverId);
  }

  Future<void> _markOrderAsDriverOnAnotherDelivery({
    required int orderId,
    required int driverId,
  }) async {
    try {
      var point = _lastSentPointByOrder[orderId];
      if (point == null) {
        final latest = await _repository.getLatestTracking(orderId);
        if (latest != null) {
          point = _TrackedPoint(lat: latest.lat, lng: latest.lng);
        }
      }

      if (point == null) {
        final pos = await _resolveTrackingPosition();
        point = _TrackedPoint(lat: pos.latitude, lng: pos.longitude);
      }

      await _repository.markDriverOnAnotherDelivery(
        orderId: orderId,
        driverId: driverId,
        lat: point.lat,
        lng: point.lng,
      );
      await TrackingCleanupScheduler.scheduleAfterDriverSwitch(orderId);
    } on TrackingPermissionDeniedException catch (_) {
      _writeDeniedOrders.add(orderId);
    } catch (_) {
      // Keep switching to the new order even if the old status cannot be saved.
    }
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

  void _startNotificationStopWatcher() {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (Platform.isAndroid && !_androidUsesCustomForeground) return;
    _notificationStopWatcher?.cancel();
    _notificationStopWatcher = Timer.periodic(const Duration(seconds: 1), (_) {
      unawaited(_handleNotificationStopRequestIfNeeded());
    });
    unawaited(_handleNotificationStopRequestIfNeeded());
  }

  Future<void> _handleNotificationStopRequestIfNeeded() async {
    if (_handlingNotificationStop) return;
    if (!Platform.isAndroid && !Platform.isIOS) return;
    if (Platform.isAndroid && !_androidUsesCustomForeground) return;

    final stopRequested =
        await TrackingForegroundService.consumeStopTrackingRequest();
    if (!stopRequested) return;

    _handlingNotificationStop = true;
    try {
      await DriverClientTrackingPauseState.markPausedByUser();
      await stopAllTrackingByUser(clearRemote: true);
    } finally {
      _handlingNotificationStop = false;
    }
  }

  Future<void> _onPosition(Position pos) async {
    if (_sharingStopped) return;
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
      unawaited(
        DriverOpsReporter.maybeArrived(
          trackingKey: orderId,
          lat: pos.latitude,
          lng: pos.longitude,
        ),
      );
    } on TrackingPermissionDeniedException catch (_) {
      _writeDeniedOrders.add(orderId);
      unawaited(pauseTrackingTemporarily(clearRemote: false));
    } catch (_) {}
  }

  Future<void> _pushPositionToFirebase(int orderId, int driverId) async {
    if (_sharingStopped) return;
    try {
      final pos = await _resolveTrackingPosition();
      final now = DateTime.now();
      await _repository.updateTracking(
        orderId: orderId,
        driverId: driverId,
        lat: pos.latitude,
        lng: pos.longitude,
      );
      _markSent(orderId, pos.latitude, pos.longitude, now);
      unawaited(
        DriverOpsReporter.maybeArrived(
          trackingKey: orderId,
          lat: pos.latitude,
          lng: pos.longitude,
        ),
      );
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

  Future<Position> _resolveTrackingPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (_) {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return last;
      rethrow;
    }
  }

  Future<void> _startTrackingSystemNotification() async {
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

  /// Delivered, cancelled, or no longer active — removes RTDB node immediately.
  Future<void> removeTrackingForFinishedOrder(int orderId) async {
    await TrackingCleanupScheduler.clearNowForFinishedOrder(
      _repository,
      orderId,
    );
    await stopTrackingForOrder(orderId, clearRemote: false);
  }

  Future<void> stopTrackingForOrder(
    int orderId, {
    bool clearRemote = false,
  }) async {
    await TrackingCleanupScheduler.cancel(orderId);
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

  Future<void> stopAllTracking({
    bool clearRemote = false,
    bool stoppedByDriver = false,
    bool markPausedForReminder = false,
  }) async {
    // Freeze GPS writes immediately so a late stream event cannot overwrite
    // the "stoppedByDriver" Firebase status with an active point.
    _sharingStopped = true;

    var activeOrderId = _activeOrderId;
    var activeDriverId = _activeDriverId;
    if (activeOrderId == null || activeDriverId == null) {
      final session = await ActiveTrackingSessionStore.load();
      if (session != null) {
        activeOrderId ??= session.orderId;
        activeDriverId ??= session.driverId;
      }
    }

    final trackedOrderIds = state.toList(growable: false);
    final remoteOrderIds = <int>{
      ...trackedOrderIds,
      if (activeOrderId != null) activeOrderId,
    };

    // Capture last known points before tearing down.
    final lastPoints = Map<int, _TrackedPoint>.from(_lastSentPointByOrder);

    // Stop the stream first — prevents race with markTrackingStoppedByDriver.
    _lastSentPointByOrder.clear();
    _lastSentAtByOrder.clear();
    _lastStreamEventAtByOrder.clear();
    state = <int>{};
    await _tearDownPositionStream(clearRemote: false);

    if (markPausedForReminder && remoteOrderIds.isNotEmpty) {
      await DriverClientTrackingPauseState.markPausedByUser();
    }

    if (clearRemote) {
      int? stoppedOrderId;
      if (stoppedByDriver && activeOrderId != null && activeDriverId != null) {
        unawaited(
          DriverOpsReporter.hide(
            reason: 'notification',
            trackingKey: activeOrderId,
          ),
        );
        _ref.read(driverHidesLocationProvider.notifier).state = true;
        final orderId = activeOrderId;
        try {
          final last = lastPoints[orderId];
          var lat = last?.lat ?? 0.0;
          var lng = last?.lng ?? 0.0;
          if (last == null) {
            try {
              final pos = await Geolocator.getCurrentPosition(
                locationSettings: const LocationSettings(
                  accuracy: LocationAccuracy.high,
                ),
              );
              lat = pos.latitude;
              lng = pos.longitude;
            } catch (_) {}
          }
          await _repository.markTrackingStoppedByDriver(
            orderId: orderId,
            driverId: activeDriverId,
            lat: lat,
            lng: lng,
          );
          stoppedOrderId = orderId;
          await TrackingCleanupScheduler.scheduleAfterDriverStop(orderId);
        } on TrackingPermissionDeniedException {
          _writeDeniedOrders.add(orderId);
        } catch (_) {}
      }

      for (final orderId in remoteOrderIds) {
        if (stoppedByDriver && orderId == stoppedOrderId) continue;
        await TrackingCleanupScheduler.cancel(orderId);
        try {
          await _repository.clearTracking(orderId);
        } on TrackingPermissionDeniedException {
          _writeDeniedOrders.add(orderId);
        } catch (_) {}
      }
    }

    // Always clear the local session when the driver stops sharing so GPS
    // toggles cannot auto-resume after a notification stop.
    await ActiveTrackingSessionStore.clear();
  }

  Future<void> pauseTrackingTemporarily({
    bool clearRemote = false,
    String? privacyReason,
  }) async {
    var activeOrderId = _activeOrderId;
    if (activeOrderId == null) {
      final session = await ActiveTrackingSessionStore.load();
      activeOrderId = session?.orderId;
    }

    final remoteOrderIds = <int>{
      ...state,
      if (activeOrderId != null) activeOrderId,
    };

    if (clearRemote && privacyReason != null && privacyReason.isNotEmpty) {
      unawaited(
        DriverOpsReporter.hide(
          reason: privacyReason,
          trackingKey: activeOrderId,
        ),
      );
    }

    if (clearRemote) {
      for (final orderId in remoteOrderIds) {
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

  Future<bool> resumeActiveSession() async {
    if (_sharedPositionSub != null) return true;
    if (await DriverClientTrackingPauseState.isPausedByUser()) return false;
    final session = await ActiveTrackingSessionStore.load();
    if (session == null) return false;
    return startTrackingForOrder(
      orderId: session.orderId,
      driverId: session.driverId,
    );
  }

  Future<void> _tearDownPositionStream({required bool clearRemote}) async {
    _notificationStopWatcher?.cancel();
    _notificationStopWatcher = null;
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

  void _noteClientCanSeeLocation() {
    _ref.read(driverHidesLocationProvider.notifier).state = false;
    unawaited(DriverOpsReporter.showAgain());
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
