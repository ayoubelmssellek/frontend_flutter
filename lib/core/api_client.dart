import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../config/api_config.dart';
import '../services/account_ban_service.dart';
import '../services/session_revoked_service.dart';
import 'device_identity.dart';
import 'etag_cache_interceptor.dart';
import 'secure_storage.dart';
import 'token_refresh_service.dart';

class ApiClient {
  static late final Dio dio;
  static bool _initialized = false;
  static const String appId = 'client';

  static const _publicEndpoints = [
    '/feature-flags',
    '/search',
    '/business-types',
    '/login',
    '/client-register',
    '/delivery-driver-register',
    '/business-owners',
    '/check-phone',
    '/verify-firebase-token',
    '/reset-password',
    '/otp/',
  ];

  static bool _isPublic(String path) {
    return _publicEndpoints.any((endpoint) => path.contains(endpoint));
  }

  static bool _isAppKeyRejection(DioException e) {
    final data = e.response?.data;
    if (data is! Map) return false;
    final error = data['error']?.toString().toLowerCase() ?? '';
    return error.contains('unauthorized app');
  }

  static bool _isRefreshCall(RequestOptions options) {
    return options.path.contains('/refresh') ||
        options.extra['skip_auth_refresh'] == true;
  }

  static void init() {
    if (_initialized) return;
    _initialized = true;

    final appSecret = dotenv.env['X_APP_SECRET']?.trim();

    dio = Dio(
      BaseOptions(
        baseUrl: baseApiUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          if (appSecret != null && appSecret.isNotEmpty)
            'XAppSecret': appSecret,
        },
      ),
    );

    // ETag/304: skip re-downloading unchanged catalog payloads.
    dio.interceptors.add(EtagCacheInterceptor());

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final identity = await DeviceIdentity.headers(appId: appId);
          options.headers.addAll(identity);

          if (!_isPublic(options.path) && !_isRefreshCall(options)) {
            final token = await SecureStorage.getToken();
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }
          return handler.next(options);
        },
        onResponse: (response, handler) async {
          if (AccountBanService.isBannedResponse(response.data)) {
            AccountBanService.show();
          } else if (SessionRevokedService.isRevokedHome(response.data) &&
              await SecureStorage.isLoggedIn()) {
            SessionRevokedService.show();
          }
          return handler.next(response);
        },
        onError: (DioException e, handler) async {
          final status = e.response?.statusCode;
          final req = e.requestOptions;

          if (status == 403 &&
              AccountBanService.isBannedResponse(e.response?.data)) {
            AccountBanService.show();
            return handler.next(e);
          }

          if (status == 401 &&
              SessionRevokedService.isRevokedResponse(e.response?.data) &&
              !_isPublic(req.path)) {
            if (await SecureStorage.isLoggedIn()) {
              SessionRevokedService.show();
            }
            return handler.next(e);
          }

          if (status != 401 ||
              _isPublic(req.path) ||
              _isRefreshCall(req) ||
              req.extra['auth_retry'] == true ||
              _isAppKeyRejection(e)) {
            return handler.next(e);
          }

          final loggedIn = await SecureStorage.isLoggedIn();
          if (!loggedIn) {
            return handler.next(e);
          }

          final newToken = await TokenRefreshService.refresh();
          if (newToken == null || newToken.isEmpty) {
            req.extra['auth_refresh_failed'] = true;
            return handler.next(e);
          }

          try {
            final opts = req;
            opts.headers['Authorization'] = 'Bearer $newToken';
            opts.extra['auth_retry'] = true;
            final response = await dio.fetch(opts);
            return handler.resolve(response);
          } catch (retryError) {
            if (retryError is DioException) {
              retryError.requestOptions.extra['auth_refresh_failed'] = true;
              return handler.next(retryError);
            }
            return handler.next(e);
          }
        },
      ),
    );
  }

  static Future<void> setAuthHeader() async {
    final token = await SecureStorage.getToken();
    if (token != null) {
      dio.options.headers['Authorization'] = 'Bearer $token';
    }
  }

  static Future<void> clearAuthHeader() async {
    await SecureStorage.deleteToken();
    dio.options.headers.remove('Authorization');
  }
}
