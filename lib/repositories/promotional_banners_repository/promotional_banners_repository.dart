import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';

class PromotionalBannersRepository {
  /// Get promotional banners from backend
  /// languageCode: 'ar', 'en', 'fr', etc.
  Future<Map<String, dynamic>> getPromotionalBanners({String? languageCode}) async {
    try {
      await ApiClient.setAuthHeader();
      
      // Add language header if provided
      final options = Options(
        headers: languageCode != null 
            ? {'Accept-Language': languageCode}
            : null,
      );
      
      final res = await ApiClient.dio.get(
        '/promotional-banners',
        options: options,
      );
      
      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'banners.success.fetched',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e, stack) {
      return {
        'success': false, 
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }
}