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
      String? store;
      bool? hit;
      if (body is Map && body['cache'] is Map) {
        store = body['cache']['store']?.toString();
        hit = body['cache']['hit'] == true;
      }
      dynamic data = body is Map ? body['data'] : body;
      if (data is Map) {
        // ignore: avoid_print
        print(
          '[CheckoutFee] GET /delivery-fees '
          'rates_store=$store cache_hit=$hit '
          'base=${data['base_delivery_fee']} '
          'per_500m=${data['per_km_fee']} '
          '(column per_km_fee = MAD per 500m, not per km) '
          'service=${data['service_fee']} '
          'extra_shop=${data['additional_shop_fee']}',
        );
      }

      return {
        'success': true,
        'data': res.data,
        'message_key':
            body is Map
                ? (body['message_key'] ?? 'delivery_fees.success.fetched')
                : 'delivery_fees.success.fetched',
      };
    } on DioException catch (e) {
      // ignore: avoid_print
      print('[CheckoutFee] GET /delivery-fees FAIL ${e.message}');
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
  }) async {
    // ignore: avoid_print
    print(
      '[CheckoutFee] quote REQUEST '
      'clientLat=$latitude clientLng=$longitude '
      'shops=$businessOwnerIds',
    );
    try {
      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.post(
        '/delivery-fees/quote',
        data: {
          'latitude': latitude,
          'longitude': longitude,
          'business_owner_ids': businessOwnerIds,
        },
      );

      final body = res.data;
      final data = body is Map && body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : (body is Map ? Map<String, dynamic>.from(body) : <String, dynamic>{});

      // ignore: avoid_print
      print(
        '[CheckoutFee] quote OK '
        'rates_store=${data['rates_store']} cache_hit=${data['rates_cache_hit']} '
        'distance_km=${data['distance_km']} '
        'per_500m=${data['per_km_fee']} '
        'base=${data['base_delivery_fee']} '
        'distance_component=${data['distance_component']} '
        'shops=${data['shops_count']} '
        'extra_shops=${data['additional_shops_fee']} '
        'delivery=${data['delivery_fee']} '
        'service=${data['service_fee']} '
        'fee_source=${data['fee_source']} '
        'formula=${data['formula']}',
      );

      return {
        'success': true,
        'data': data,
        'message_key': 'delivery_fees.success.quoted',
      };
    } on DioException catch (e) {
      // ignore: avoid_print
      print('[CheckoutFee] quote FAIL dio=${e.message} status=${e.response?.statusCode}');
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
      };
    } on SocketException {
      // ignore: avoid_print
      print('[CheckoutFee] quote FAIL no internet');
      return {
        'success': false,
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      // ignore: avoid_print
      print('[CheckoutFee] quote FAIL $e');
      return {
        'success': false,
        'error_key': ErrorMapper.handleGenericError(e),
      };
    }
  }
}
