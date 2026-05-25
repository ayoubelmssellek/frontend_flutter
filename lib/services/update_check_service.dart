import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UpdateCheckService {
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  Future<Map<String, dynamic>> checkForUpdate() async {
    try {
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      final String currentVersion = packageInfo.version;
      final String buildNumber = packageInfo.buildNumber;
      final String platform = Platform.isIOS ? 'ios' : 'android';
      final String languageCode = await _currentLanguageCode();

      final data = {
        'current_version': currentVersion,
        'build_number': buildNumber,
        'platform': platform,
        'app_language': languageCode,
        'language': languageCode,
      };

      final response = await ApiClient.dio.post('/check-version', data: data);

      final responseData = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};

      if (responseData['success'] == true) {
        final platformData = _platformData(responseData, platform);
        final bypassVersion = _asString(
          _readPlatformField(responseData, platformData, platform, const [
            'maintenance_bypass_version',
            'bypass_version',
          ]),
          '',
        );
        final bypassBuildNumber = _asString(
          _readPlatformField(responseData, platformData, platform, const [
            'maintenance_bypass_build_number',
            'maintenance_bypass_build',
            'bypass_build_number',
            'bypass_build',
          ]),
          '',
        );
        final bypassAllowedRaw = _readPlatformField(
          responseData,
          platformData,
          platform,
          const ['maintenance_bypass_allowed', 'bypass_allowed'],
        );

        return {
          'success': true,
          'current_version': currentVersion,
          'build_number': buildNumber,
          'platform': platform,
          'app_language': languageCode,
          'maintenance_mode': _asBool(
            _readPlatformField(responseData, platformData, platform, const [
              'maintenance_mode',
              'maintenance_enabled',
              'is_maintenance',
            ]),
          ),
          'maintenance_bypass_version': bypassVersion,
          'maintenance_bypass_build_number': bypassBuildNumber,
          'maintenance_bypass_allowed': _maintenanceBypassAllowed(
            rawValue: bypassAllowedRaw,
            currentVersion: currentVersion,
            buildNumber: buildNumber,
            bypassVersion: bypassVersion,
            bypassBuildNumber: bypassBuildNumber,
          ),
          'maintenance_message': _asString(
            _readPlatformField(responseData, platformData, platform, const [
              'maintenance_message',
              'message',
            ]),
            '',
          ),
          'update_available': _asBool(
            _readPlatformField(responseData, platformData, platform, const [
              'update_available',
            ]),
          ),
          'latest_version': _asString(
            _readPlatformField(responseData, platformData, platform, const [
              'latest_version',
              'version',
            ]),
            currentVersion,
          ),
          'force_update': _asBool(
            _readPlatformField(responseData, platformData, platform, const [
              'force_update',
              'required',
            ]),
          ),
          'update_url': _asString(
            _readPlatformField(responseData, platformData, platform, const [
              'update_url',
            ]),
            '',
          ),
          'release_notes': _asString(
            _readPlatformField(responseData, platformData, platform, const [
              'release_notes',
            ]),
            '',
          ),
        };
      }

      return {'success': true, 'update_available': false};
    } on DioException catch (e) {
      return {
        'success': false,
        'update_available': false,
        'error_key': ErrorMapper.handleDioError(e),
      };
    } on SocketException {
      return {
        'success': false,
        'update_available': false,
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false,
        'update_available': false,
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }

  Map<String, dynamic> _platformData(
    Map<String, dynamic> responseData,
    String platform,
  ) {
    const containerKeys = [
      'platform_data',
      'platform_settings',
      'maintenance_settings',
      'maintenance_by_platform',
      'maintenance',
      'versions',
      'version_settings',
      'app_versions',
    ];

    final merged = <String, dynamic>{};
    for (final key in containerKeys) {
      final scoped = _extractPlatformEntry(responseData[key], platform);
      if (scoped.isNotEmpty) {
        merged.addAll(scoped);
      }
    }
    return merged;
  }

  Map<String, dynamic> _extractPlatformEntry(dynamic source, String platform) {
    if (source is Map) {
      final normalized = Map<String, dynamic>.from(source);
      final direct = normalized[platform] ?? normalized[platform.toUpperCase()];
      if (direct is Map) {
        return Map<String, dynamic>.from(direct);
      }

      final sourcePlatform = normalized['platform']?.toString().toLowerCase();
      if (sourcePlatform == platform) {
        return normalized;
      }
    }

    if (source is List) {
      for (final item in source) {
        if (item is! Map) continue;
        final normalized = Map<String, dynamic>.from(item);
        if (normalized['platform']?.toString().toLowerCase() == platform) {
          return normalized;
        }
      }
    }

    return <String, dynamic>{};
  }

  dynamic _readPlatformField(
    Map<String, dynamic> responseData,
    Map<String, dynamic> platformData,
    String platform,
    List<String> keys,
  ) {
    for (final key in keys) {
      if (platformData.containsKey(key)) {
        return platformData[key];
      }
    }

    for (final key in keys) {
      final prefixedKey = '${platform}_$key';
      if (responseData.containsKey(prefixedKey)) {
        return responseData[prefixedKey];
      }

      final suffixedKey = '${key}_$platform';
      if (responseData.containsKey(suffixedKey)) {
        return responseData[suffixedKey];
      }
    }

    for (final key in keys) {
      if (responseData.containsKey(key)) {
        return responseData[key];
      }
    }

    return null;
  }

  bool _maintenanceBypassAllowed({
    required dynamic rawValue,
    required String currentVersion,
    required String buildNumber,
    required String bypassVersion,
    required String bypassBuildNumber,
  }) {
    if (rawValue != null) {
      return _asBool(rawValue);
    }

    if (bypassVersion.trim().isNotEmpty &&
        bypassVersion.trim() == currentVersion.trim()) {
      return true;
    }

    if (bypassBuildNumber.trim().isNotEmpty &&
        bypassBuildNumber.trim() == buildNumber.trim()) {
      return true;
    }

    return false;
  }

  bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final normalized = value.trim().toLowerCase();
      return normalized == 'true' ||
          normalized == '1' ||
          normalized == 'yes' ||
          normalized == 'on' ||
          normalized == 'required';
    }
    return false;
  }

  String _asString(dynamic value, String fallback) {
    if (value == null) return fallback;
    return value.toString();
  }

  Future<String> _currentLanguageCode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString('locale')?.trim().toLowerCase();
      if (_isSupportedLanguage(saved)) {
        return saved!;
      }

      final selectedLanguage = await _secureStorage.read(key: 'app_language');
      if (_isSupportedLanguage(selectedLanguage)) {
        return selectedLanguage!;
      }
    } catch (_) {}

    return 'ar';
  }

  bool _isSupportedLanguage(String? languageCode) {
    return languageCode == 'ar' || languageCode == 'en' || languageCode == 'fr';
  }
}
