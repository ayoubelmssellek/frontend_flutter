// lib/core/error_mapper.dart
import 'package:dio/dio.dart';

  
class ErrorMapper {
  static String? extractMessageKey(Map<String, dynamic> response) {
    return response['message_key']?.toString() ?? 
           response['error_key']?.toString();
  }
  
  static String getMessageType(String messageKey) {
    if (messageKey.contains('success')) return 'success';
    if (messageKey.contains('warning')) return 'warning';
    if (messageKey.contains('error')) return 'error';
    if (messageKey.contains('unauthenticated')) return 'token_error';
    return 'info';
  }
  
  static String handleDioError(DioException e) {
    if (e.response?.data is Map) {
      final data = e.response!.data as Map;
      final errorKey = data['error_key']?.toString();
      if (errorKey != null) return errorKey;
      final messageKey = data['message_key']?.toString();
      if (messageKey != null) return messageKey;
      final errorText = data['error']?.toString().toLowerCase() ?? '';
      if (errorText.contains('unauthorized app')) {
        return 'error.unauthorized_app';
      }
    }
    
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.unknown) {
      return 'error.no_internet';
    }
    
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return 'error.timeout';
    }
    
    if (e.response?.statusCode == 500) return 'error.server';
    if (e.response?.statusCode == 401) return 'auth.errors.unauthenticated';
    if (e.response?.statusCode == 422) return 'error.validation';
    
    return 'error.unknown'; // ✅ بدون contains
  }
  
  static String handleGenericError(dynamic error) {
    return 'error.unknown'; // ✅ بدون contains
  }
}