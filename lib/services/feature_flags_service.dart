import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:food_app/config/feature_flags_defaults.dart';
import 'package:food_app/core/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remote feature switches — never block the UI on the network.
///
/// 1. Bundled defaults (instant).
/// 2. Last session disk cache (instant on cold start).
/// 3. Background fetch or passive merge from GET /home `features`.
/// 4. Changes apply on next read / notifier tick (not mid-navigation).
class FeatureFlagsService extends ChangeNotifier {
  FeatureFlagsService._();
  static final FeatureFlagsService instance = FeatureFlagsService._();

  static const _prefsKey = 'feature_flags_cache_v1';
  static const _minRefreshInterval = Duration(hours: 6);
  static const _resumeMinInterval = Duration(seconds: 90);

  Map<String, bool> _active = Map<String, bool>.from(kFeatureFlagDefaults);
  int _version = 0;
  DateTime? _lastFetchAt;
  DateTime? _lastResumeFetchAt;
  bool _refreshInFlight = false;

  Map<String, bool> get snapshot => Map<String, bool>.from(_active);

  bool isOn(String key) => _active[key] ?? kFeatureFlagDefaults[key] ?? false;

  /// Load disk cache before first frame (call from main()).
  Future<void> warm() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final flags = decoded['flags'];
      final version = decoded['version'];
      if (flags is Map) {
        _mergeFlags(Map<String, dynamic>.from(flags), notify: false);
      }
      if (version is int) {
        _version = version;
      } else if (version is num) {
        _version = version.toInt();
      }
      final fetched = decoded['fetched_at'];
      if (fetched is String) {
        _lastFetchAt = DateTime.tryParse(fetched);
      }
    } catch (_) {}
  }

  /// Kill-switch path: app returns to foreground or user taps Home tab.
  Future<void> refreshOnResume() async {
    if (_lastResumeFetchAt != null &&
        DateTime.now().difference(_lastResumeFetchAt!) < _resumeMinInterval) {
      return;
    }
    _lastResumeFetchAt = DateTime.now();
    await refreshInBackground(force: true);
  }

  /// Fire-and-forget network refresh (after UI is visible).
  Future<void> refreshInBackground({bool force = false}) async {
    if (_refreshInFlight) return;
    if (!force &&
        _lastFetchAt != null &&
        DateTime.now().difference(_lastFetchAt!) < _minRefreshInterval) {
      return;
    }
    _refreshInFlight = true;
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get(
        '/feature-flags',
        options: Options(extra: const {'skip_auth_refresh': true}),
      );
      final body = res.data;
      if (body is! Map || body['success'] != true) return;
      final data = body['data'];
      if (data is! Map) return;
      final flags = data['flags'];
      if (flags is Map) {
        applyFromServer(
          Map<String, dynamic>.from(flags),
          version: data['version'],
        );
      }
    } catch (_) {
      // Keep cached / defaults — kill switch should fail open for UX unless
      // you explicitly turn a flag off server-side and client already cached it.
    } finally {
      _refreshInFlight = false;
    }
  }

  /// Passive update when /home BFF includes `features` (no extra request).
  void applyFromHome(Map<String, dynamic>? data) {
    if (data == null || data.isEmpty) return;
    final raw = data['features'];
    final version = data['features_version'];
    if (raw is! Map) return;
    applyFromServer(
      Map<String, dynamic>.from(raw),
      version: version,
      persist: true,
    );
  }

  void applyFromServer(
    Map<String, dynamic> flags, {
    dynamic version,
    bool persist = true,
  }) {
    final nextVersion = version is int
        ? version
        : version is num
            ? version.toInt()
            : _version;
    if (nextVersion > 0 && nextVersion <= _version && _version > 0) {
      // Same or older server template — still merge in case a single key changed.
    }
    final changed = _mergeFlags(flags);
    _version = nextVersion > 0 ? nextVersion : _version;
    _lastFetchAt = DateTime.now();
    if (persist) {
      unawaited(_persist());
    }
    if (changed) {
      notifyListeners();
    }
  }

  bool _mergeFlags(Map<String, dynamic> flags, {bool notify = true}) {
    var changed = false;
    for (final entry in flags.entries) {
      final key = entry.key;
      final v = entry.value;
      final boolValue = v == true || v == 1 || v == '1' || v == 'true';
      final prior = _active[key] ?? kFeatureFlagDefaults[key];
      if (prior != boolValue) {
        changed = true;
      }
      _active[key] = boolValue;
    }
    if (notify && changed) {
      notifyListeners();
    }
    return changed;
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey,
        jsonEncode({
          'flags': _active,
          'version': _version,
          'fetched_at': (_lastFetchAt ?? DateTime.now()).toIso8601String(),
        }),
      );
    } catch (_) {}
  }
}
