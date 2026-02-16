import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';


import 'package:flutter/foundation.dart';

class PromotionalBannersRepository {
  /// Get promotional banners from backend
  /// languageCode: 'ar', 'en', 'fr', etc.
  Future<Map<String, dynamic>> getPromotionalBanners({String? languageCode}) async {
    try {
      if (kDebugMode) {
        print('🔍 [PromotionalBanners] Starting request...');
        print('🌍 [PromotionalBanners] Language: ${languageCode ?? "default"}');
      }
      
      await ApiClient.setAuthHeader();
      
      if (kDebugMode) {
        print('✅ [PromotionalBanners] Auth header set');
      }
      
      // Add language header if provided
      final options = Options(
        headers: languageCode != null 
            ? {'Accept-Language': languageCode}
            : null,
      );
      
      if (kDebugMode) {
        print('📤 [PromotionalBanners] Making GET request to /promotional-banners');
        print('📋 [PromotionalBanners] Headers: ${options.headers}');
      }
      
      final res = await ApiClient.dio.get(
        '/promotional-banners',
        options: options,
      );
      
      if (kDebugMode) {
        print('✅ [PromotionalBanners] Response received');
        print('📊 [PromotionalBanners] Status Code: ${res.statusCode}');
        print('📦 [PromotionalBanners] Response Data: ${res.data}');
      }
      
      // ✅ Check if response data is null
      if (res.data == null) {
        if (kDebugMode) {
          print('⚠️ [PromotionalBanners] Response data is null!');
        }
        return {
          'success': false,
          'error_key': 'error.empty_response',
        };
      }
      
      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'banners.success.fetched',
      };
    } on DioException catch (e) {
      if (kDebugMode) {
        print('❌ [PromotionalBanners] DioException:');
        print('   Type: ${e.type}');
        print('   Message: ${e.message}');
        print('   Response: ${e.response?.data}');
        print('   Status Code: ${e.response?.statusCode}');
      }
      
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
      };
    } on SocketException catch (e) {
      if (kDebugMode) {
        print('❌ [PromotionalBanners] SocketException: ${e.message}');
      }
      
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e, stack) {
      if (kDebugMode) {
        print('❌ [PromotionalBanners] Unexpected Error: $e');
        print('📍 [PromotionalBanners] Stack Trace: $stack');
      }
      
      return {
        'success': false, 
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }
}