import 'dart:async';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/device_identity.dart';
import 'package:food_app/core/jwt_utils.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/services/account_ban_service.dart';
import 'package:food_app/services/session_revoked_service.dart';

/// Instagram-style session keep-alive: rotate JWT before/when it expires.
/// Never clears the stored token — callers must not log the user out on expiry.
class TokenRefreshService {
  TokenRefreshService._();

  static Completer<String?>? _inFlight;
  static DateTime? _lastSuccessAt;

  /// Refresh if missing/expired/near expiry. Returns latest token or null.
  static Future<String?> ensureFreshToken({
    Duration refreshIfExpiresWithin = const Duration(minutes: 30),
    bool force = false,
  }) async {
    final current = await SecureStorage.getToken();
    if (current == null || current.isEmpty) return null;

    if (!force &&
        !JwtUtils.isExpired(current) &&
        !JwtUtils.expiresWithin(current, refreshIfExpiresWithin)) {
      return current;
    }

    return refresh(currentToken: current);
  }

  /// Call POST /refresh. Serializes concurrent callers onto one request.
  /// Retries a few times on transient failures — never deletes the JWT.
  static Future<String?> refresh({String? currentToken}) async {
    if (_inFlight != null) {
      return _inFlight!.future;
    }

    final completer = Completer<String?>();
    _inFlight = completer;

    try {
      final token = currentToken ?? await SecureStorage.getToken();
      if (token == null || token.isEmpty) {
        completer.complete(null);
        return null;
      }

      String? newToken;
      Object? lastError;

      for (var attempt = 0; attempt < 3; attempt++) {
        try {
          final identity = await DeviceIdentity.headers(appId: ApiClient.appId);
          final refreshDio = Dio(
            BaseOptions(
              baseUrl: ApiClient.dio.options.baseUrl,
              connectTimeout: ApiClient.dio.options.connectTimeout,
              receiveTimeout: ApiClient.dio.options.receiveTimeout,
              headers: Map<String, dynamic>.from(ApiClient.dio.options.headers)
                ..addAll(identity)
                ..['Authorization'] = 'Bearer $token'
                ..['Accept'] = 'application/json',
            ),
          );

          final res = await refreshDio.post(
            '/refresh',
            options: Options(extra: {'skip_auth_refresh': true}),
          );
          final data = res.data;
          if (data is Map) {
            newToken = data['token']?.toString();
          }
          if (newToken != null && newToken.isNotEmpty) {
            break;
          }
        } catch (e) {
          lastError = e;
          if (e is DioException &&
              e.response?.statusCode == 403 &&
              AccountBanService.isBannedResponse(e.response?.data)) {
            AccountBanService.show();
            completer.complete(null);
            return null;
          }
          if (e is DioException &&
              e.response?.statusCode == 401 &&
              SessionRevokedService.isRevokedResponse(e.response?.data)) {
            SessionRevokedService.show();
            completer.complete(null);
            return null;
          }
          await Future<void>.delayed(Duration(milliseconds: 350 * (attempt + 1)));
        }
      }

      if (newToken == null || newToken.isEmpty) {
        // Keep old token; next API call / resume will try again.
        assert(() {
          // ignore: avoid_print
          print('TokenRefreshService.refresh failed: $lastError');
          return true;
        }());
        completer.complete(null);
        return null;
      }

      await SecureStorage.setToken(newToken);
      await ApiClient.setAuthHeader();
      _lastSuccessAt = DateTime.now();
      completer.complete(newToken);
      return newToken;
    } catch (_) {
      completer.complete(null);
      return null;
    } finally {
      _inFlight = null;
    }
  }

  static DateTime? get lastSuccessAt => _lastSuccessAt;
}
