import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';

class DeliveryFeesRepository {
  /// Get delivery fees configuration from backend
  Future<Map<String, dynamic>> getDeliveryFees() async {
    try {
      await ApiClient.setAuthHeader();
      
      final res = await ApiClient.dio.get('/delivery-fees');
      
      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'delivery_fees.success.fetched',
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