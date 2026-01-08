// ============================================
// 1. UPDATE CHECK SERVICE
// ============================================
// File: services/update_check_service.dart

import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:package_info_plus/package_info_plus.dart';

class UpdateCheckService {
  
  // Check if update is available
  Future<Map<String, dynamic>> checkForUpdate() async {
    try {
      // Get current app version
      final PackageInfo packageInfo = await PackageInfo.fromPlatform();
      final String currentVersion = packageInfo.version;
      final String buildNumber = packageInfo.buildNumber;
      
      final data = {
        'current_version': currentVersion,
        'build_number': buildNumber,
        'platform': Platform.isIOS ? 'ios' : 'android',
      };
      
      final response = await ApiClient.dio.post(
        '/check-version',
        data: data,
      );
      
      if (response.data['success'] == true) {
        return {
          'success': true,
          'update_available': response.data['update_available'] ?? false,
          'latest_version': response.data['latest_version'] ?? currentVersion,
          'force_update': response.data['force_update'] ?? false,
          'update_url': response.data['update_url'] ?? '',
          'release_notes': response.data['release_notes'] ?? '',
        };
      }
      
      return {
        'success': true,
        'update_available': false,
      };
      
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


