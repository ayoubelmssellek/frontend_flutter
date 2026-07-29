import 'dart:io';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';

class CartSuggestionsRepository {
  /// Frequently-bought-together suggestions from order co-purchase data.
  Future<Map<String, dynamic>> fetchComplementary({
    required List<Map<String, int>> items,
    int limit = 8,
  }) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.post(
        '/cart/suggestions',
        data: {
          'items': items,
          'limit': limit,
        },
      );
      final body = res.data;
      if (body is Map && body['success'] == true) {
        return {
          'success': true,
          'data': body['data'] is List ? body['data'] : const [],
        };
      }
      return {
        'success': false,
        'error_key': 'cart.suggestions_failed',
        'data': const [],
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
        'data': const [],
      };
    } on SocketException {
      return {
        'success': false,
        'error_key': 'error.no_internet',
        'data': const [],
      };
    } catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleGenericError(e),
        'data': const [],
      };
    }
  }
}
