import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';

class RatingRepository {
  /// ✅ Rate delivery driver or owner
  Future<Map<String, dynamic>> rateDriverOrOwner({
    required int? driverId,
    required int? ownerId,
    required int? orderId,
    required int rating,
    String? comment,
  }) async {
    try {
      await ApiClient.setAuthHeader();
      
      final data = {
        'rating': rating,
        if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
        if (driverId != null) 'driver_id': driverId,
        if (ownerId != null) 'owner_id': ownerId,
        if (orderId != null) 'order_id': orderId,
      };
      
      final res = await ApiClient.dio.post(
        '/client-rate',
        data: data,
      );
      
      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'rating.success.submitted',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e, stack) {
      return {
        'success': false, 
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }

  /// ✅ Get last delivered order for rating
  Future<Map<String, dynamic>> getLastOrderForRating() async {
    try {
      await ApiClient.setAuthHeader();
      
      final res = await ApiClient.dio.get('/client/last-order');
      
      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'rating.success.last_order_fetched',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e, stack) {
      return {
        'success': false, 
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }

  /// ✅ Mark order as skipped (not rated)
  Future<Map<String, dynamic>> markOrderAsSkipped(int orderId) async {
    try {
      await ApiClient.setAuthHeader();
      
      final res = await ApiClient.dio.put('/client/mark-as-skipped/$orderId');
      
      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'rating.success.skipped',
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e, stack) {
      return {
        'success': false, 
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }
}