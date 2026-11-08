import 'dart:io';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';

/// GET /home — single round-trip for client home (catalog + optional personal slices).
class HomeRepository {
  Future<Map<String, dynamic>> getHome({String? languageCode}) async {
    try {
      await ApiClient.setAuthHeader();

      final options = Options(
        headers: languageCode != null && languageCode.isNotEmpty
            ? {'Accept-Language': languageCode}
            : null,
      );

      final res = await ApiClient.dio.get('/home', options: options);
      final body = res.data;

      if (body is Map && body['success'] == true && body['data'] is Map) {
        final data = Map<String, dynamic>.from(body['data'] as Map);
        return {
          'success': true,
          'data': data,
        };
      }

      return {
        'success': false,
        'error_key': 'error.generic',
        'data': body,
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
        'status_code': e.response?.statusCode,
      };
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }
}
