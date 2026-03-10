import 'dart:async';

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

    final hasAccess = await _ensureLocationAccess();
    if (!hasAccess) return false;

    try {
      final initial = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      await _repository.updateTracking(
        orderId: orderId,
        driverId: driverId,
        lat: initial.latitude,
        lng: initial.longitude,
      );
    } catch (_) {
      return false;
    }

    final stream = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 10,
      ),
    );

    final sub = stream.listen((pos) async {
      try {
        await _repository.updateTracking(
          orderId: orderId,
          driverId: driverId,
          lat: pos.latitude,
          lng: pos.longitude,
        );
      } catch (_) {}
    });

    _subscriptions[orderId] = sub;
    state = {...state, orderId};
    return true;
  }

  Future<void> stopTrackingForOrder(
    int orderId, {
    bool clearRemote = false,
  }) async {
    final sub = _subscriptions.remove(orderId);
    await sub?.cancel();

    if (clearRemote) {
      try {
        await _repository.clearTracking(orderId);
      } catch (_) {}
    }

    final next = {...state};
    next.remove(orderId);
    state = next;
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
    for (final sub in _subscriptions.values) {
      sub.cancel();
    }
    _subscriptions.clear();
    super.dispose();
  }
}
