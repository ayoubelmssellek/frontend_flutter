import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../repositories/tracking_repository.dart';

/// When Firebase `tracking/{orderId}` is removed:
/// 1. **Temporary tracking states** — after [temporaryStateRetention] (4h)
///    so the client can read states like `stoppedByDriver` or
///    `driver_on_another_delivery`.
/// 2. **Order finished** — immediately on delivered/cancelled via [clearNowForFinishedOrder].
class TrackingCleanupScheduler {
  TrackingCleanupScheduler._();

  static const _prefsKey = 'tracking_pending_cleanup_v1';

  /// How long a temporary tracking node stays before automatic RTDB delete.
  static const Duration temporaryStateRetention = Duration(hours: 4);

  static final Map<int, Timer> _timers = <int, Timer>{};
  static TrackingRepository? _repository;

  static void attach(TrackingRepository repository) {
    _repository = repository;
    unawaited(runDueCleanups());
  }

  static Future<void> scheduleAfterDriverStop(int orderId) {
    return schedule(orderId, DateTime.now().add(temporaryStateRetention));
  }

  static Future<void> scheduleAfterDriverSwitch(int orderId) {
    return schedule(orderId, DateTime.now().add(temporaryStateRetention));
  }

  /// Delivered/cancelled: delete now and cancel any pending 4h cleanup.
  static Future<void> clearNowForFinishedOrder(
    TrackingRepository repository,
    int orderId,
  ) {
    return _deleteRemote(repository, orderId);
  }

  static Future<void> schedule(int orderId, DateTime deleteAt) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    final map = _decode(raw);
    map['$orderId'] = deleteAt.millisecondsSinceEpoch;
    await prefs.setString(_prefsKey, jsonEncode(map));
    _armTimer(orderId, deleteAt);
  }

  static Future<void> cancel(int orderId) async {
    _timers.remove(orderId)?.cancel();
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    final map = _decode(raw);
    map.remove('$orderId');
    if (map.isEmpty) {
      await prefs.remove(_prefsKey);
    } else {
      await prefs.setString(_prefsKey, jsonEncode(map));
    }
  }

  static Future<void> runDueCleanups() async {
    final repo = _repository;
    if (repo == null) return;

    final prefs = await SharedPreferences.getInstance();
    final map = _decode(prefs.getString(_prefsKey));
    if (map.isEmpty) return;

    final now = DateTime.now();
    for (final entry in map.entries.toList()) {
      final orderId = int.tryParse(entry.key);
      if (orderId == null) continue;

      final deleteAt = DateTime.fromMillisecondsSinceEpoch(entry.value);
      if (!deleteAt.isAfter(now)) {
        await _deleteRemote(repo, orderId);
      } else {
        _armTimer(orderId, deleteAt);
      }
    }
  }

  static Map<String, int> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return <String, int>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return <String, int>{};
      return decoded.map(
        (key, value) => MapEntry('$key', (value as num).toInt()),
      );
    } catch (_) {
      return <String, int>{};
    }
  }

  static void _armTimer(int orderId, DateTime deleteAt) {
    _timers.remove(orderId)?.cancel();
    final delay = deleteAt.difference(DateTime.now());
    if (delay <= Duration.zero) {
      unawaited(_deleteRemote(_repository!, orderId));
      return;
    }
    _timers[orderId] = Timer(delay, () {
      unawaited(_deleteRemote(_repository!, orderId));
    });
  }

  static Future<void> _deleteRemote(
    TrackingRepository repository,
    int orderId,
  ) async {
    await cancel(orderId);
    try {
      await repository.clearTracking(orderId);
    } catch (_) {}
  }
}
