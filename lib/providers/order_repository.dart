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

  Future<List<ClientOrder>> getClientOrders(int clientId) async {
    try {
      // ✅ ADD: Check token first
      final token = await SecureStorage.getToken();
      if (token == null || token.isEmpty) {
        print('🚫 No token available, skipping order fetch (guest mode)');
        return []; // Return empty, don't throw error
      }

      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.get('/client/orders');

      if (res.statusCode == 200) {
        List<dynamic> ordersData;

        // Handle different response formats
        if (res.data is List) {
          ordersData = res.data as List<dynamic>;
        } else if (res.data is Map &&
            res.data['success'] == true &&
            res.data['orders'] is List) {
          ordersData = res.data['orders'] as List<dynamic>;
        } else if (res.data is Map && res.data['data'] is List) {
          ordersData = res.data['data'] as List<dynamic>;
        } else {
          return [];
        }

        final orders = <ClientOrder>[];

        for (final orderJson in ordersData) {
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
          print('🚫 Guest mode: Token not provided for orders');
          return []; // Return empty instead of throwing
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
        'message_key': res.data['message_key'] ?? 'order.success.details_fetched',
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

  /// ✅ Cancel order
  Future<Map<String, dynamic>> cancelOrder(int orderId) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.put('/orders/$orderId/cancel');
      
      return {
        'success': true,
        'data': res.data,
        'message_key': res.data['message_key'] ?? 'order.success.cancelled',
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