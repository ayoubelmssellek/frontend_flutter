// services/error_handler_service.dart
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/pages/auth/token_expired_page.dart';

class ErrorHandlerService {
  static bool isTokenError(dynamic error) {
    if (error is DioException) {
      if (error.response?.statusCode == 401) {
        if (error.requestOptions.extra['auth_refresh_failed'] == true) {
          return true;
        }
        final responseData = error.response?.data;
        if (responseData is Map) {
          final message = responseData['message']?.toString().toLowerCase() ?? '';
          final errorMsg = responseData['error']?.toString().toLowerCase() ?? '';

          if (message.contains('token not provided') ||
              message.contains('token absent') ||
              errorMsg.contains('token not provided') ||
              errorMsg.contains('token absent')) {
            return false;
          }

          final tokenKeywords = [
            'token',
            'expired',
            'invalid',
            'unauthorized',
            'unauthenticated',
            'authentication',
            'session',
          ];

          return tokenKeywords.any(
            (keyword) => message.contains(keyword) || errorMsg.contains(keyword),
          );
        }
        // Generic 401 with no body — treat as auth failure after interceptor ran.
        return true;
      }
    }

    if (error is String) {
      final errorLower = error.toLowerCase();

      if (errorLower.contains('token not provided') ||
          errorLower.contains('token absent')) {
        return false;
      }

      return errorLower.contains('token') ||
          errorLower.contains('expired') ||
          errorLower.contains('401') ||
          errorLower.contains('unauthorized');
    }

    return false;
  }

  /// Returns true if token error was handled (navigated to session-expired UI).
  /// Dio already tries silent /refresh in [ApiClient]; this only runs when that failed.
  static bool handleApiError({
    required dynamic error,
    required BuildContext context,
    String? customMessage,
    bool skipGuestModeErrors = true,
  }) {
    if (!isTokenError(error)) {
      return false;
    }

    String errorMessage =
        customMessage ?? tr('error_handler.session_expired_message');
    if (error is DioException && error.response?.data is Map) {
      final message = error.response?.data['message']?.toString();
      if (message != null && message.isNotEmpty) {
        errorMessage = message;
      }
    }

    if (skipGuestModeErrors) {
      final errorStr = error.toString().toLowerCase();
      if (errorStr.contains('token not provided') ||
          errorStr.contains('token absent')) {
        return false;
      }
    }

    SecureStorage.deleteToken();

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => TokenExpiredPage(
          message: errorMessage,
          allowGuestMode: true,
        ),
      ),
      (route) => false,
    );

    return true;
  }

  static String getErrorMessage(dynamic error) {
    if (error is DioException) {
      if (error.response != null) {
        final errorData = error.response!.data;
        if (errorData is Map && errorData['message'] != null) {
          return errorData['message'].toString();
        }
      }
      return tr(
        'error_handler.network_error',
        namedArgs: {
          'message': error.message ?? tr('error_handler.unknown'),
        },
      );
    }

    if (error is String) {
      return error;
    }

    return tr('error_handler.unexpected_error');
  }
}
