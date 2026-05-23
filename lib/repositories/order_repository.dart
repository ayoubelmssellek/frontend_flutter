// lib/repositories/order_repository.dart
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/models/client_order_model.dart';

class OrderRepository {
  /// ✅ إنشاء طلب جديد
  Future<Map<String, dynamic>> createOrder(
    Map<String, dynamic> orderData,
  ) async {
    try {
      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.post('/create-order', data: orderData);

      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'order.success.created',
      };
    } on DioException catch (e) {
      final responseData = e.response?.data;
      String? backendMessage;
      if (responseData is Map) {
        backendMessage =
            (responseData['message'] ??
                    responseData['error'] ??
                    responseData['error_message'])
                ?.toString();
      }

      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
        'message': backendMessage,
        'data': responseData,
        'status_code': e.response?.statusCode,
      };
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  /// Validate promo code and return pricing preview before final order submit.
  Future<Map<String, dynamic>> validatePromoCode(
    Map<String, dynamic> payload,
  ) async {
    try {
      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.post(
        '/promo-codes/validate',
        data: payload,
      );
      final data = res.data;

      if (data is Map<String, dynamic> && data['success'] == true) {
        final pricing = _extractPricingMap(data);
        return {
          'success': true,
          'data': data,
          'pricing': pricing ?? <String, dynamic>{},
          'message_key': data['message_key'] ?? 'checkout.promo_applied_hint',
        };
      }

      return {
        'success': false,
        'error_key':
            (data is Map ? data['error_key'] : null) ??
            'checkout.invalid_promo',
        'message': (data is Map ? (data['message'] ?? data['error']) : null)
            ?.toString(),
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
        'message':
            (e.response?.data is Map
                    ? (e.response!.data['message'] ??
                          e.response!.data['error'] ??
                          e.response!.data['error_message'])
                    : null)
                ?.toString(),
        'data': e.response?.data,
      };
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Map<String, dynamic>? _extractPricingMap(dynamic data) {
    if (data is! Map<String, dynamic>) return null;

    final direct = data['pricing'];
    if (direct is Map<String, dynamic>) return direct;

    final order = data['order'];
    if (order is Map<String, dynamic> &&
        order['pricing'] is Map<String, dynamic>) {
      return order['pricing'] as Map<String, dynamic>;
    }

    final nested = data['data'];
    if (nested is Map<String, dynamic>) {
      if (nested['pricing'] is Map<String, dynamic>) {
        return nested['pricing'] as Map<String, dynamic>;
      }

      final hasPricingFields =
          nested.containsKey('subtotal_price') ||
          nested.containsKey('discount_amount') ||
          nested.containsKey('delivery_fee') ||
          nested.containsKey('service_fee') ||
          nested.containsKey('total_price');

      if (hasPricingFields) return nested;
    }

    final hasRootPricingFields =
        data.containsKey('subtotal_price') ||
        data.containsKey('discount_amount') ||
        data.containsKey('delivery_fee') ||
        data.containsKey('service_fee') ||
        data.containsKey('total_price');

    if (hasRootPricingFields) return data;

    return null;
  }

  ({List<dynamic> orders, String format})? _extractOrdersList(dynamic data) {
    if (data is List) {
      return (orders: data, format: 'list');
    }

    if (data is! Map) return null;

    if (data['success'] == true && data['orders'] is List) {
      return (orders: data['orders'] as List<dynamic>, format: 'map_orders');
    }

    if (data['data'] is List) {
      return (orders: data['data'] as List<dynamic>, format: 'map_data');
    }

    final nestedData = data['data'];
    if (nestedData is Map && nestedData['orders'] is List) {
      return (
        orders: nestedData['orders'] as List<dynamic>,
        format: 'map_data_orders',
      );
    }

    if (nestedData is Map && nestedData['data'] is List) {
      return (
        orders: nestedData['data'] as List<dynamic>,
        format: 'map_data_data',
      );
    }

    return null;
  }

  Future<List<ClientOrder>> getClientOrders(
    int clientId, {
    String caller = 'unknown',
  }) async {
    try {
      // ✅ ADD: Check token first
      final token = await SecureStorage.getToken();
      if (token == null || token.isEmpty) {
        return []; // Return empty, don't throw error
      }

      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.get('/client/orders');

      if (res.statusCode == 200) {
        final extracted = _extractOrdersList(res.data);
        if (extracted == null) {
          return [];
        }

        final ordersData = extracted.orders;

        final orders = <ClientOrder>[];

        for (int i = 0; i < ordersData.length; i++) {
          final orderJson = ordersData[i];
          try {
            // Use the fromJson method to parse the order
            final order = ClientOrder.fromJson(orderJson);
            orders.add(order);
          } catch (e) {
            // Create empty order as fallback
            orders.add(ClientOrder.empty());
          }
        }

        return orders;
      } else {
        return [];
      }
    } on DioException catch (e) {
      // ✅ MODIFIED: Don't propagate "token not provided" errors in guest mode
      if (e.response?.statusCode == 401) {
        final message =
            e.response?.data?['message']?.toString().toLowerCase() ?? '';
        if (message.contains('token not provided') ||
            message.contains('token absent')) {
          return []; // Return empty instead of throwing
        }
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<List<ClientOrder>> getActiveClientOrders(
    int clientId, {
    String caller = 'unknown',
  }) async {
    try {
      final token = await SecureStorage.getToken();
      if (token == null || token.isEmpty) {
        return [];
      }

      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.get('/client/orders/active');

      if (res.statusCode == 200) {
        final extracted = _extractOrdersList(res.data);
        if (extracted == null) {
          return [];
        }

        final ordersData = extracted.orders;

        final orders = <ClientOrder>[];

        for (int i = 0; i < ordersData.length; i++) {
          final orderJson = ordersData[i];
          try {
            orders.add(ClientOrder.fromJson(orderJson));
          } catch (e) {
            orders.add(ClientOrder.empty());
          }
        }

        return orders;
      } else {
        return [];
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        final message =
            e.response?.data?['message']?.toString().toLowerCase() ?? '';
        if (message.contains('token not provided') ||
            message.contains('token absent')) {
          return [];
        }
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// ✅ جلب طلبات المستخدم (Legacy - returns Map for backward compatibility)
  Future<Map<String, dynamic>> getClientOrdersLegacy() async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get('/client/orders');

      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'order.success.fetched',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  /// ✅ Get order details by ID (Returns ClientOrder object)
  Future<ClientOrder> getOrderDetails(int orderId) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get('/orders/$orderId');

      if (res.data['success'] == true) {
        return ClientOrder.fromJson(res.data['order']);
      } else {
        throw Exception(res.data['message'] ?? 'Failed to load order details');
      }
    } on DioException catch (e) {
      throw Exception(ErrorMapper.handleDioError(e));
    } on SocketException {
      throw Exception('error.no_internet');
    } catch (e) {
      throw Exception('order.errors.unexpected');
    }
  }

  /// ✅ جلب تفاصيل طلب محدد (Legacy - returns Map for backward compatibility)
  Future<Map<String, dynamic>> getOrderDetailsById(String orderId) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get('/orders/$orderId');

      return {
        'success': true,
        'data': res.data,
        'message_key':
            res.data['message_key'] ?? 'order.success.details_fetched',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  /// ✅ Cancel order with reason
  Future<Map<String, dynamic>> cancelOrder(
    int databaseId,
    String reason,
  ) async {
    try {
      await ApiClient.setAuthHeader();
      final path = '/orders/$databaseId';
      final payload = {'reason': reason};
      final res = await ApiClient.dio.put(path, data: payload);
      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'order.success.cancelled',
      };
    } on DioException catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleDioError(e)};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }
}
