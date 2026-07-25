import 'dart:async';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/jwt_utils.dart';
import 'package:food_app/core/secure_storage.dart';

/// Instagram-style session keep-alive: rotate JWT before/when it expires.
class TokenRefreshService {
  TokenRefreshService._();

  static Completer<String?>? _inFlight;
  static DateTime? _lastSuccessAt;

  /// Refresh if missing/expired/near expiry. Returns latest token or null.
  static Future<String?> ensureFreshToken({
    Duration refreshIfExpiresWithin = const Duration(minutes: 15),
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

      // Use a bare Dio call so the auth interceptor cannot recurse on /refresh.
      final refreshDio = Dio(
        BaseOptions(
          baseUrl: ApiClient.dio.options.baseUrl,
          connectTimeout: ApiClient.dio.options.connectTimeout,
          receiveTimeout: ApiClient.dio.options.receiveTimeout,
          headers: Map<String, dynamic>.from(ApiClient.dio.options.headers)
            ..['Authorization'] = 'Bearer $token'
            ..['Accept'] = 'application/json',
        ),
      );

      final res = await refreshDio.post('/refresh');
      final data = res.data;
      String? newToken;
      if (data is Map) {
        newToken = data['token']?.toString();
      }

      if (newToken == null || newToken.isEmpty) {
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
