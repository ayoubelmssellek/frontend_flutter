import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:package_info_plus/package_info_plus.dart';

class UpdateCheckService {
  Future<Map<String, dynamic>> checkForUpdate() async {
    try {
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      final String currentVersion = packageInfo.version;
      final String buildNumber = packageInfo.buildNumber;

      final data = {
        'current_version': currentVersion,
        'build_number': buildNumber,
        'platform': Platform.isIOS ? 'ios' : 'android',
      };

      final response = await ApiClient.dio.post('/check-version', data: data);

      final responseData = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};

      if (responseData['success'] == true) {
        return {
          'success': true,
          'current_version': currentVersion,
          'build_number': buildNumber,
          'platform': data['platform'],
          'maintenance_mode': responseData['maintenance_mode'] ?? false,
          'maintenance_bypass_version':
              responseData['maintenance_bypass_version'] ?? '',
          'maintenance_bypass_allowed':
              responseData['maintenance_bypass_allowed'] ?? false,
          'maintenance_message': responseData['maintenance_message'] ?? '',
          'update_available': responseData['update_available'] ?? false,
          'latest_version': responseData['latest_version'] ?? currentVersion,
          'force_update': responseData['force_update'] ?? false,
          'update_url': responseData['update_url'] ?? '',
          'release_notes': responseData['release_notes'] ?? '',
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
}
