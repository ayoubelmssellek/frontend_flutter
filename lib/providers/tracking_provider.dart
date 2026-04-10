import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../repositories/tracking_repository.dart';

final trackingRepositoryProvider = Provider<TrackingRepository>((ref) {
  return TrackingRepository();
});

final trackingControllerProvider =
    StateNotifierProvider<TrackingController, Set<int>>((ref) {
      return TrackingController(ref.read(trackingRepositoryProvider));
    });

class TrackingController extends StateNotifier<Set<int>> {
  final TrackingRepository _repository;
  final Map<int, StreamSubscription<Position>> _subscriptions = {};
  final Map<int, Timer> _pollers = {};
  final Map<int, _TrackedPoint> _lastSentPointByOrder = {};
  final Map<int, DateTime> _lastSentAtByOrder = {};
  final Map<int, DateTime> _lastStreamEventAtByOrder = {};
  final Set<int> _writeDeniedOrders = <int>{};

  // Adaptive write policy similar to large delivery apps:
  // fast driving -> tighter updates, slow/idle -> relaxed updates.
  static const Duration _fastWriteInterval = Duration(seconds: 5);
  static const double _fastWriteDistanceMeters = 12;
  static const Duration _normalWriteInterval = Duration(seconds: 8);
  static const double _normalWriteDistanceMeters = 20;
  static const Duration _idleWriteInterval = Duration(seconds: 15);
  static const double _idleWriteDistanceMeters = 35;
  static const double _idleSpeedMps = 1.0;
  static const double _normalSpeedMps = 6.0;
  static const Duration _streamStaleThreshold = Duration(seconds: 12);

  TrackingController(this._repository) : super(<int>{});

  Stream<DriverTrackingPoint?> trackingStreamForOrder(int orderId) {
    return _repository.listenTracking(orderId);
  }

  Future<bool> startTrackingForOrder({
    required int orderId,
    required int driverId,
  }) async {
    if (_subscriptions.containsKey(orderId)) {
      return true;
    }

    if (_writeDeniedOrders.contains(orderId)) {
      return false;
    }

    final hasAccess = await _ensureLocationAccess();
    if (!hasAccess) return false;

    try {
      final initial = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      final now = DateTime.now();
      await _repository.updateTracking(
        orderId: orderId,
        driverId: driverId,
        lat: initial.latitude,
        lng: initial.longitude,
      );
      _markSent(orderId, initial.latitude, initial.longitude, now);
      if (kDebugMode) {
        debugPrint(
          '[Tracking] Initial update sent for order $orderId: ${initial.latitude}, ${initial.longitude}',
        );
      }
    } on TrackingPermissionDeniedException catch (e) {
      _writeDeniedOrders.add(orderId);
      if (kDebugMode) {
        debugPrint('[Tracking] $e');
      }
      return false;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Tracking] Failed initial update for order $orderId: $e');
      }
      return false;
    }

    final stream = Geolocator.getPositionStream(
      locationSettings: _buildLiveTrackingSettings(),
    );

    final sub = stream.listen((pos) async {
      final now = DateTime.now();
      _lastStreamEventAtByOrder[orderId] = now;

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
        if (kDebugMode) {
          debugPrint(
            '[Tracking] Stream update order $orderId: ${pos.latitude}, ${pos.longitude}',
          );
        }
      } on TrackingPermissionDeniedException catch (e) {
        _writeDeniedOrders.add(orderId);
        if (kDebugMode) {
          debugPrint('[Tracking] $e');
        }
        unawaited(stopTrackingForOrder(orderId, clearRemote: false));
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[Tracking] Stream update failed for order $orderId: $e');
        }
      }
    });

    _subscriptions[orderId] = sub;

    // Keep a fallback poller for iOS only. Android already has a reliable
    // foreground stream and enabling both increases duplicate writes/cost.
    _pollers[orderId]?.cancel();
    if (Platform.isIOS) {
      _pollers[orderId] = Timer.periodic(const Duration(seconds: 5), (
        timer,
      ) async {
        if (!_subscriptions.containsKey(orderId)) {
          timer.cancel();
          return;
        }

        final lastStreamAt = _lastStreamEventAtByOrder[orderId];
        if (lastStreamAt != null &&
            DateTime.now().difference(lastStreamAt) < _streamStaleThreshold) {
          return;
        }

        try {
          final pos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.high,
            timeLimit: const Duration(seconds: 8),
          );

          final now = DateTime.now();
          if (!_shouldSendUpdate(orderId, pos, now)) {
            return;
          }

          await _repository.updateTracking(
            orderId: orderId,
            driverId: driverId,
            lat: pos.latitude,
            lng: pos.longitude,
          );
          _markSent(orderId, pos.latitude, pos.longitude, now);
          if (kDebugMode) {
            debugPrint(
              '[Tracking] Poller update order $orderId: ${pos.latitude}, ${pos.longitude}',
            );
          }
        } on TrackingPermissionDeniedException catch (e) {
          _writeDeniedOrders.add(orderId);
          if (kDebugMode) {
            debugPrint('[Tracking] $e');
          }
          unawaited(stopTrackingForOrder(orderId, clearRemote: false));
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
              '[Tracking] Poller update failed for order $orderId: $e',
            );
          }
        }
      });
    }

    state = {...state, orderId};
    return true;
  }

  Future<bool> switchActiveTrackingToOrder({
    required int orderId,
    required int driverId,
    bool clearRemoteForOthers = true,
  }) async {
    final trackedOrderIds = state.toList(growable: false);
    for (final trackedOrderId in trackedOrderIds) {
      if (trackedOrderId == orderId) continue;
      await stopTrackingForOrder(
        trackedOrderId,
        clearRemote: clearRemoteForOthers,
      );
    }

    return startTrackingForOrder(orderId: orderId, driverId: driverId);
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

    return AndroidSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 5),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Driver tracking active',
        notificationText: 'Sharing live location for delivery',
        enableWakeLock: true,
      ),
    );
  }

  Future<void> stopTrackingForOrder(
    int orderId, {
    bool clearRemote = false,
  }) async {
    final poller = _pollers.remove(orderId);
    poller?.cancel();

    final sub = _subscriptions.remove(orderId);
    await sub?.cancel();

    _lastSentPointByOrder.remove(orderId);
    _lastSentAtByOrder.remove(orderId);
    _lastStreamEventAtByOrder.remove(orderId);

    if (clearRemote) {
      try {
        await _repository.clearTracking(orderId);
      } on TrackingPermissionDeniedException {
        _writeDeniedOrders.add(orderId);
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
            '[Tracking] Failed to clear remote tracking for $orderId: $e',
          );
        }
      }
    }

    final next = {...state};
    next.remove(orderId);
    state = next;

    if (kDebugMode) {
      debugPrint('[Tracking] Stopped tracking for order $orderId');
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

    // Send when enough time has passed or enough movement happened.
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
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return false;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return false;
    }

    return true;
  }

  @override
  void dispose() {
    for (final timer in _pollers.values) {
      timer.cancel();
    }
    _pollers.clear();

    for (final sub in _subscriptions.values) {
      sub.cancel();
    }
    _subscriptions.clear();

    _lastSentPointByOrder.clear();
    _lastSentAtByOrder.clear();
    _lastStreamEventAtByOrder.clear();
    _writeDeniedOrders.clear();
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
