import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:uuid/uuid.dart';

/// Stable install id + app version for security forensics headers.
class DeviceIdentity {
  DeviceIdentity._();

  static const _storage = FlutterSecureStorage();
  static const _deviceKey = 'device_fingerprint_v1';

  static String? _cachedFingerprint;
  static String? _cachedAppVersion;
  static Future<void>? _warming;

  static Future<void> warm() {
    return _warming ??= _load();
  }

  static Future<void> _load() async {
    try {
      var fingerprint = await _storage.read(key: _deviceKey);
      if (fingerprint == null || fingerprint.trim().isEmpty) {
        fingerprint = const Uuid().v4();
        await _storage.write(key: _deviceKey, value: fingerprint);
      }
      _cachedFingerprint = fingerprint.trim();
    } catch (_) {
      _cachedFingerprint ??= const Uuid().v4();
    }

    try {
      final info = await PackageInfo.fromPlatform();
      _cachedAppVersion = '${info.version}+${info.buildNumber}';
    } catch (_) {
      _cachedAppVersion ??= 'unknown';
    }
  }

  static Future<Map<String, String>> headers({required String appId}) async {
    await warm();
    return {
      'X-Device-Fingerprint': _cachedFingerprint ?? 'unknown',
      'X-App-Id': appId,
      'X-App-Version': _cachedAppVersion ?? 'unknown',
    };
  }
}
