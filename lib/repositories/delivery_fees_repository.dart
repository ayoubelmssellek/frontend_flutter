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
      final body = res.data;

      return {
        'success': true,
        'data': res.data,
        'message_key':
            body is Map
                ? (body['message_key'] ?? 'delivery_fees.success.fetched')
                : 'delivery_fees.success.fetched',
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
    } catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }

  /// Server-side quote: max(base, (km / 0.5) × per_500m_rate) + extra shops
  Future<Map<String, dynamic>> quoteDeliveryFees({
    required double latitude,
    required double longitude,
    required List<int> businessOwnerIds,
    List<int> variableBusinessOwnerIds = const [],
    Map<int, int> variableItemCounts = const {},
  }) async {
    try {
      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.post(
        '/delivery-fees/quote',
        data: {
          'latitude': latitude,
          'longitude': longitude,
          'business_owner_ids': businessOwnerIds,
          if (variableItemCounts.isNotEmpty)
            'variable_item_counts': {
              for (final e in variableItemCounts.entries)
                e.key.toString(): e.value,
            }
          else if (variableBusinessOwnerIds.isNotEmpty)
            'variable_business_owner_ids': variableBusinessOwnerIds,
        },
      );

      final body = res.data;
      final data = body is Map && body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : (body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{});

      return {
        'success': true,
        'data': data,
        'message_key': 'delivery_fees.success.quoted',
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
    } catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }
}
