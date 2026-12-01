// services/error_handler_service.dart
import 'package:flutter/material.dart';
import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/token_refresh_service.dart';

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

  /// On auth/token errors: silent refresh only. Never navigate to login / session UI.
  /// Returns true so callers skip scary "session expired" handling.
  static bool handleApiError({
    required dynamic error,
    required BuildContext context,
    String? customMessage,
    bool skipGuestModeErrors = true,
  }) {
    if (!isTokenError(error)) {
      return false;
    }

    if (skipGuestModeErrors) {
      final errorStr = error.toString().toLowerCase();
      if (errorStr.contains('token not provided') ||
          errorStr.contains('token absent')) {
        return false;
      }
    }

    // Keep the user in-app — refresh in the background like nothing happened.
    // ignore: discarded_futures
    TokenRefreshService.ensureFreshToken(force: true);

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
