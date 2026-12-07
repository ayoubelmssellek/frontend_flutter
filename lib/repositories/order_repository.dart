// lib/repositories/order_repository.dart
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/models/service_request_model.dart';

class ClientOrdersPageResult {
  const ClientOrdersPageResult({
    required this.orders,
    required this.hasMore,
    required this.page,
  });

  final List<ClientOrder> orders;
  final bool hasMore;
  final int page;
}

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

  Future<ClientOrdersPageResult> getClientOrdersPage({
    int page = 1,
    int perPage = 10,
    String caller = 'unknown',
    bool chatInbox = false,
  }) async {
    try {
      final token = await SecureStorage.getToken();
      if (token == null || token.isEmpty) {
        return const ClientOrdersPageResult(orders: [], hasMore: false, page: 1);
      }

      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.get(
        '/client/orders',
        queryParameters: {
          'page': page,
          'per_page': perPage,
          if (chatInbox) 'chat_inbox': 1,
        },
      );

      if (res.statusCode != 200) {
        return ClientOrdersPageResult(orders: [], hasMore: false, page: page);
      }

      final extracted = _extractOrdersList(res.data);
      final ordersData = extracted?.orders ?? const <dynamic>[];
      final orders = <ClientOrder>[];
      for (final orderJson in ordersData) {
        try {
          if (orderJson is Map<String, dynamic>) {
            orders.add(ClientOrder.fromJson(orderJson));
          } else if (orderJson is Map) {
            orders.add(ClientOrder.fromJson(Map<String, dynamic>.from(orderJson)));
          } else {
            orders.add(ClientOrder.empty());
          }
        } catch (_) {
          orders.add(ClientOrder.empty());
        }
      }

      bool hasMore = false;
      final data = res.data;
      if (data is Map) {
        final meta = data['meta'];
        if (meta is Map) {
          hasMore = meta['has_more'] == true;
        } else {
          hasMore = orders.length >= perPage;
        }
      }

      return ClientOrdersPageResult(
        orders: orders,
        hasMore: hasMore,
        page: page,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        return ClientOrdersPageResult(orders: [], hasMore: false, page: page);
      }
      return ClientOrdersPageResult(orders: [], hasMore: false, page: page);
    } catch (_) {
      return ClientOrdersPageResult(orders: [], hasMore: false, page: page);
    }
  }

  Future<List<ClientOrder>> getClientOrders(
    int clientId, {
    String caller = 'unknown',
  }) async {
    // Backward-compatible: first page only (home/upsert paths).
    final page = await getClientOrdersPage(page: 1, caller: caller);
    return page.orders;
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
      final res = await ApiClient.dio.get('/client/orders/$orderId');

      final data = res.data;
      if (data is Map && data['success'] == true) {
        final orderNode = data['order'] ?? data['data'];
        if (orderNode is Map) {
          return ClientOrder.fromJson(Map<String, dynamic>.from(orderNode));
        }
      }
      throw Exception(
        (data is Map ? data['message'] : null)?.toString() ??
            'Failed to load order details',
      );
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

  Future<Map<String, dynamic>> getOrderMessages(
    int orderId, {
    int afterId = 0,
  }) async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.get(
        '/orders/$orderId/messages',
        queryParameters: {if (afterId > 0) 'after_id': afterId},
      );
      final data = res.data;
      if (data is! Map || data['success'] != true) {
        return {
          'success': false,
          'error_key': data is Map
              ? (data['error_key'] ?? 'api.error')
              : 'api.error',
          'status_code': res.statusCode,
        };
      }
      final map = data['data'] is Map
          ? Map<String, dynamic>.from(data['data'] as Map)
          : <String, dynamic>{};
      final list = map['messages'];
      final messages = <ServiceRequestMessage>[];
      if (list is List) {
        for (final item in list) {
          if (item is Map) {
            messages.add(
              ServiceRequestMessage.fromJson(Map<String, dynamic>.from(item)),
            );
          }
        }
      }
      return {
        'success': true,
        'messages': messages,
        'chat_room_id': map['chat_room_id']?.toString(),
      };
    } on DioException catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(e),
        'status_code': e.response?.statusCode,
      };
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': ErrorMapper.handleGenericError(e)};
    }
  }

  Future<Map<String, dynamic>> sendOrderMessage(
    int orderId,
    String body, {
    String? clientMsgId,
    String type = 'text',
    String caption = '',
  }) async {
    final note = caption.trim();
    Future<Map<String, dynamic>> post({required bool includeClientId}) async {
      try {
        await ApiClient.setAuthHeader();
        final res = await ApiClient.dio.post(
          '/orders/$orderId/messages',
          data: {
            'body': body,
            'type': type,
            if (note.isNotEmpty) 'caption': note,
            if (includeClientId &&
                clientMsgId != null &&
                clientMsgId.isNotEmpty)
              'client_msg_id': clientMsgId,
          },
        );
        final data = res.data;
        if (data is! Map || data['success'] != true) {
          return {
            'success': false,
            'error_key': data is Map
                ? (data['error_key'] ?? 'api.error')
                : 'api.error',
            'status_code': res.statusCode,
            'raw': data,
          };
        }
        final parsed = _parseSentOrderMessage(data['data']) ??
            _parseSentOrderMessage(data);
        return {
          'success': true,
          'message': parsed,
          'data': data['data'],
          'raw': data,
        };
      } on DioException catch (e) {
        return {
          'success': false,
          'error_key': ErrorMapper.handleDioError(e),
          'status_code': e.response?.statusCode,
          'data': e.response?.data,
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

    var result = await post(includeClientId: true);
    if (result['success'] != true && result['status_code'] == 422) {
      result = await post(includeClientId: false);
    }
    return result;
  }

  ServiceRequestMessage? _parseSentOrderMessage(dynamic raw) {
    if (raw is! Map) return null;
    final map = Map<String, dynamic>.from(raw);
    if (map.containsKey('id') &&
        (map.containsKey('body') || map.containsKey('sender_role'))) {
      try {
        return ServiceRequestMessage.fromJson(map);
      } catch (_) {}
    }
    for (final key in ['message', 'data']) {
      final inner = map[key];
      if (inner is Map) {
        try {
          return ServiceRequestMessage.fromJson(
            Map<String, dynamic>.from(inner),
          );
        } catch (_) {}
      }
    }
    return null;
  }

  Future<Map<String, dynamic>?> fetchFirebaseCustomToken() async {
    try {
      await ApiClient.setAuthHeader();
      final res = await ApiClient.dio.post('/firebase/custom-token');
      final data = res.data;
      if (data is! Map || data['success'] != true) return null;
      final inner = data['data'];
      if (inner is Map) return Map<String, dynamic>.from(inner);
      return null;
    } catch (_) {
      return null;
    }
  }
}
