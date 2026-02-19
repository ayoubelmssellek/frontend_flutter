// lib/repositories/order_repository.dart
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/models/client_order_model.dart';

class OrderRepository {
  /// ✅ إنشاء طلب جديد
 // ============================================================
// DEBUG VERSION of createOrder
// All logs prefixed with [CREATE_ORDER_DEBUG] for easy filtering.
// ============================================================

Future<Map<String, dynamic>> createOrder(
  Map<String, dynamic> orderData,
) async {
  debugPrint('[CREATE_ORDER_DEBUG] ──────────────────────────────────────');
  debugPrint('[CREATE_ORDER_DEBUG] createOrder() called');
  debugPrint('[CREATE_ORDER_DEBUG] timestamp: ${DateTime.now()}');
  debugPrint('[CREATE_ORDER_DEBUG] orderData keys: ${orderData.keys.toList()}');
  debugPrint('[CREATE_ORDER_DEBUG] full orderData: $orderData');

  try {
    // ── 1. Auth header ──────────────────────────────────────
    debugPrint('[CREATE_ORDER_DEBUG] Setting auth header…');
    await ApiClient.setAuthHeader();
    debugPrint('[CREATE_ORDER_DEBUG] Auth header set');
    debugPrint('[CREATE_ORDER_DEBUG] Current headers: ${ApiClient.dio.options.headers}');

    // ── 2. POST request ─────────────────────────────────────
    debugPrint('[CREATE_ORDER_DEBUG] POSTing to: ${ApiClient.dio.options.baseUrl}/create-order');
    final res = await ApiClient.dio.post('/create-order', data: orderData);

    // ── 3. Raw response ─────────────────────────────────────
    debugPrint('[CREATE_ORDER_DEBUG] ✅ Response received');
    debugPrint('[CREATE_ORDER_DEBUG]   statusCode : ${res.statusCode}');
    debugPrint('[CREATE_ORDER_DEBUG]   headers    : ${res.headers}');
    debugPrint('[CREATE_ORDER_DEBUG]   raw data   : ${res.data}');
    debugPrint('[CREATE_ORDER_DEBUG]   data type  : ${res.data.runtimeType}');

    // ── 4. message_key extraction ───────────────────────────
    final messageKey = res.data['message_key'];
    debugPrint('[CREATE_ORDER_DEBUG]   message_key found in response: $messageKey');
    debugPrint('[CREATE_ORDER_DEBUG]   using message_key: ${messageKey ?? 'order.success.created (fallback)'}');

    final result = {
      'success': true,
      'data': res.data,
      'message_key': messageKey ?? 'order.success.created',
    };
    debugPrint('[CREATE_ORDER_DEBUG] Returning success result: $result');
    return result;

  } on DioException catch (e) {
    debugPrint('[CREATE_ORDER_DEBUG] 🔥 DioException caught');
    debugPrint('[CREATE_ORDER_DEBUG]   type           : ${e.type}');
    debugPrint('[CREATE_ORDER_DEBUG]   message        : ${e.message}');
    debugPrint('[CREATE_ORDER_DEBUG]   statusCode     : ${e.response?.statusCode}');
    debugPrint('[CREATE_ORDER_DEBUG]   response data  : ${e.response?.data}');
    debugPrint('[CREATE_ORDER_DEBUG]   response hdrs  : ${e.response?.headers}');
    debugPrint('[CREATE_ORDER_DEBUG]   requestUrl     : ${e.requestOptions.uri}');
    debugPrint('[CREATE_ORDER_DEBUG]   requestHeaders : ${e.requestOptions.headers}');
    debugPrint('[CREATE_ORDER_DEBUG]   requestData    : ${e.requestOptions.data}');
    debugPrint('[CREATE_ORDER_DEBUG]   stackTrace     :\n${e.stackTrace}');

    // Common DioException type hints
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        debugPrint('[CREATE_ORDER_DEBUG]   ⚠️  HINT: Connection timed out – server unreachable or slow');
        break;
      case DioExceptionType.receiveTimeout:
        debugPrint('[CREATE_ORDER_DEBUG]   ⚠️  HINT: Server took too long to respond');
        break;
      case DioExceptionType.sendTimeout:
        debugPrint('[CREATE_ORDER_DEBUG]   ⚠️  HINT: Request took too long to send – payload might be too large');
        break;
      case DioExceptionType.badResponse:
        debugPrint('[CREATE_ORDER_DEBUG]   ⚠️  HINT: Server returned ${e.response?.statusCode} – check response data above');
        break;
      case DioExceptionType.cancel:
        debugPrint('[CREATE_ORDER_DEBUG]   ⚠️  HINT: Request was cancelled');
        break;
      case DioExceptionType.connectionError:
        debugPrint('[CREATE_ORDER_DEBUG]   ⚠️  HINT: No connection – possibly no internet or wrong base URL');
        break;
      default:
        debugPrint('[CREATE_ORDER_DEBUG]   ⚠️  HINT: Unknown Dio error type: ${e.type}');
    }

    final errorKey = ErrorMapper.handleDioError(e);
    debugPrint('[CREATE_ORDER_DEBUG]   mapped error_key: $errorKey');

    return {
      'success': false,
      'error_key': errorKey,
    };

  } on SocketException catch (e) {
    debugPrint('[CREATE_ORDER_DEBUG] 🔥 SocketException caught');
    debugPrint('[CREATE_ORDER_DEBUG]   message: ${e.message}');
    debugPrint('[CREATE_ORDER_DEBUG]   address: ${e.address}');
    debugPrint('[CREATE_ORDER_DEBUG]   port   : ${e.port}');
    debugPrint('[CREATE_ORDER_DEBUG]   ⚠️  HINT: Device has no internet or DNS failed');

    return {
      'success': false,
      'error_key': 'error.no_internet',
    };

  } catch (e, stackTrace) {
    debugPrint('[CREATE_ORDER_DEBUG] 🔥 Unexpected exception caught');
    debugPrint('[CREATE_ORDER_DEBUG]   type      : ${e.runtimeType}');
    debugPrint('[CREATE_ORDER_DEBUG]   toString  : $e');
    debugPrint('[CREATE_ORDER_DEBUG]   stackTrace:\n$stackTrace');

    final errorKey = ErrorMapper.handleGenericError(e);
    debugPrint('[CREATE_ORDER_DEBUG]   mapped error_key: $errorKey');

    return {
      'success': false,
      'error_key': errorKey,
    };

  } finally {
    debugPrint('[CREATE_ORDER_DEBUG] createOrder() finished');
    debugPrint('[CREATE_ORDER_DEBUG] ──────────────────────────────────────');
  }
}
  Future<List<ClientOrder>> getClientOrders(int clientId) async {
    try {
      // ✅ ADD: Check token first
      final token = await SecureStorage.getToken();
      if (token == null || token.isEmpty) {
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