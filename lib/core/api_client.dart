import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../config/api_config.dart';
import 'secure_storage.dart';

class ApiClient {
  static late final Dio dio;

  static void init() {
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

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final publicEndpoints = [
            '/search',
            '/business-types',
            '/login',
            '/client-register',
            '/delivery-driver-register',
            '/business-owners',
            '/check-phone',
            '/verify-firebase-token',
            '/app-feature-flags',
          ];

          final needsAuth = !publicEndpoints.any(
            (endpoint) => options.path.contains(endpoint),
          );

          if (needsAuth) {
            final token = await SecureStorage.getToken();
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            }
          }

          return handler.next(options);
        },
        onResponse: (response, handler) {
          return handler.next(response);
        },
        onError: (DioException e, handler) {
          return handler.next(e);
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
