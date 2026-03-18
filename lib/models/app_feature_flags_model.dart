// lib/models/app_feature_flags_model.dart
//
// Scalable feature-flags model.
// Each flag defaults to true (fail-open) so the app works normally
// even when the backend is unreachable.
//
// To add a new flag:
//   1. Add a named getter below.
//   2. Add the same key to [defaults()].
//   3. Handle it in the Laravel backend (see feature_flags table).

class AppFeatureFlags {
  final Map<String, bool> _flags;

  const AppFeatureFlags._(this._flags);

  // ──────────────────────────────────────────────
  // Factory constructors
  // ──────────────────────────────────────────────

  /// All features enabled — used while loading or on network error.
  factory AppFeatureFlags.defaults() => const AppFeatureFlags._({
    'show_track_order': true,
    'show_call_driver': true,
    'show_sms_driver': true,
  });

  /// Parse the backend response.
  /// Accepts both shapes:
  ///   { "flags": { "show_track_order": true, ... } }
  ///   { "show_track_order": true, ... }
  factory AppFeatureFlags.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> raw;
    if (json['flags'] is Map) {
      raw = Map<String, dynamic>.from(json['flags'] as Map);
    } else {
      raw = json;
    }

    final parsed = <String, bool>{};
    raw.forEach((key, value) {
      if (value is bool) {
        parsed[key] = value;
      } else if (value is int) {
        parsed[key] = value != 0;
      } else if (value is String) {
        parsed[key] = value == '1' || value.toLowerCase() == 'true';
      }
    });

    // Start from defaults so any missing key keeps its default value
    final merged = AppFeatureFlags.defaults()._flags.map(
      (k, v) => MapEntry(k, parsed.containsKey(k) ? parsed[k]! : v),
    )..addAll(parsed); // also forward-compat unknown keys

    return AppFeatureFlags._(merged);
  }

  // ──────────────────────────────────────────────
  // Generic accessor (for dynamic / future keys)
  // ──────────────────────────────────────────────

  /// Read any flag by key. Returns [defaultValue] if the key is unknown.
  bool get(String key, {bool defaultValue = true}) =>
      _flags[key] ?? defaultValue;

  // ──────────────────────────────────────────────
  // Named getters — add one per feature flag
  // ──────────────────────────────────────────────

  bool get showTrackOrder => get('show_track_order');
  bool get showCallDriver => get('show_call_driver');
  bool get showSmsDriver => get('show_sms_driver');

  // ──────────────────────────────────────────────
  // Debug / introspection
  // ──────────────────────────────────────────────

  Map<String, bool> toMap() => Map.unmodifiable(_flags);

  @override
  String toString() => 'AppFeatureFlags($_flags)';
}
