import 'dart:io';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/models/support_link.dart';

class SupportLinksRepository {
  Future<Map<String, dynamic>> fetchLinks() async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get('/support-links');
      final body = res.data;
      List<dynamic> raw = const [];
      if (body is Map && body['data'] is List) {
        raw = body['data'] as List;
      } else if (body is List) {
        raw = body;
      }
      final items = raw
          .whereType<Map>()
          .map((e) => SupportLink.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.title.isNotEmpty && e.value.isNotEmpty)
          .toList();
      return {'success': true, 'data': items};
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }
}
