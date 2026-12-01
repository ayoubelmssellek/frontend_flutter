import 'dart:io';

import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/models/survey_model.dart';

class SurveyRepository {
  Future<Map<String, dynamic>> fetchActive() async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get('/surveys/active');
      final body = res.data;
      if (body is! Map || body['success'] != true) {
        return {'success': false, 'survey': null};
      }
      final raw = body['survey'];
      if (raw is! Map) {
        return {'success': true, 'survey': null};
      }
      return {
        'success': true,
        'survey': Survey.fromJson(Map<String, dynamic>.from(raw)),
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
        'survey': null,
      };
    } on SocketException {
      return {
        'success': false,
        'error_key': 'error.no_internet',
        'survey': null,
      };
    } catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleGenericError(e),
        'survey': null,
      };
    }
  }

  Future<Map<String, dynamic>> respond({
    required int surveyId,
    required String status,
    Map<String, dynamic>? answers,
  }) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.post(
        '/surveys/$surveyId/respond',
        data: {
          'status': status,
          if (answers != null) 'answers': answers,
        },
      );
      final body = res.data;
      if (body is Map && body['success'] == true) {
        return {'success': true};
      }
      return {
        'success': false,
        'error_key': body is Map
            ? (body['message']?.toString() ?? 'error.unknown')
            : 'error.unknown',
      };
    } on DioException catch (e) {
      final code = e.response?.statusCode;
      if (code == 404 || code == 403) {
        return {
          'success': false,
          'gone': true,
          'error_key': 'surveys.no_longer_available',
        };
      }
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
      };
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }
}
