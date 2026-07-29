// repositories/delivery_repository.dart
// ignore_for_file: empty_catches

import 'dart:io';

import 'package:dio/dio.dart';
import '../models/order_model.dart';
import '../models/delivery_driver_model.dart';
import '../core/api_client.dart';
import '../core/error_mapper.dart';

class DeliveryRepository {
  final Dio dio;

  DeliveryRepository({required this.dio});

  // Get delivery drivers - UPDATED to Map pattern
  Future<Map<String, dynamic>> getDeliveryDrivers() async {
    try {
      final response = await dio.get('/drivers');

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        List<DeliveryDriver> drivers = [];

        // ✅ Handle array response
        if (data is List) {
          for (var item in data) {
            if (item is Map<String, dynamic>) {
              try {
                drivers.add(DeliveryDriver.fromJson(item));
              } catch (e) {}
            }
          }
          return {
            'success': true,
            'message_key': 'delivery.success.drivers_fetched',
            'data': drivers,
          };
        }
        // ✅ Handle object response
        else if (data is Map) {
          List<dynamic> driversList;

          if (data.containsKey('data')) {
            driversList = data['data'] ?? [];
          } else if (data.containsKey('drivers')) {
            driversList = data['drivers'] ?? [];
          } else if (data.containsKey('results')) {
            driversList = data['results'] ?? [];
          } else {
            driversList = [];
          }

          for (var item in driversList) {
            if (item is Map<String, dynamic>) {
              try {
                drivers.add(DeliveryDriver.fromJson(item));
              } catch (e) {}
            }
          }

          return {
            'success': data['success'] ?? true,
            'message_key':
                data['message_key'] ?? 'delivery.success.drivers_fetched',
            'data': drivers,
          };
        }
        // ✅ Handle other cases
        else {
          return {
            'success': true,
            'message_key': 'delivery.success.drivers_fetched',
            'data': [],
          };
        }
      } else {
        return {
          'success': false,
          'error_key': ErrorMapper.handleDioError(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              type: DioExceptionType.badResponse,
            ),
          ),
        };
      }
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
      return {'success': false, 'error_key': 'error.unknown'};
    }
  }

  Future<Map<String, dynamic>> getDriverComments(int driverId) async {
    try {
      final response = await dio.get('/drivers/$driverId/comments');

      if (response.statusCode == 200) {
        final data = response.data;

        if (data is List) {
          return {
            'success': true,
            'driver_id': driverId,
            'count': data.length,
            'comments': data,
            'rating_breakdown': <dynamic>[],
          };
        }

        if (data is Map<String, dynamic>) {
          final successValue = data['success'];
          final bool success = successValue is bool
              ? successValue
              : !(data.containsKey('error_key') || data.containsKey('error'));

          final comments = data['comments'] is List
              ? data['comments'] as List
              : <dynamic>[];

          final ratingBreakdown = data['rating_breakdown'] is List
              ? data['rating_breakdown'] as List
              : <dynamic>[];

          return {
            'success': success,
            'driver_id': data['driver_id'] ?? driverId,
            'count': data['count'] ?? comments.length,
            'comments': comments,
            'rating_breakdown': ratingBreakdown,
            'avg_rating': data['avg_rating'],
            'total_reviews': data['total_reviews'],
            'error_key': data['error_key'],
          };
        }

        return {
          'success': true,
          'driver_id': driverId,
          'count': 0,
          'comments': <dynamic>[],
          'rating_breakdown': <dynamic>[],
        };
      }

      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(
          DioException(
            requestOptions: response.requestOptions,
            response: response,
            type: DioExceptionType.badResponse,
          ),
        ),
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
      return {'success': false, 'error_key': 'error.unknown'};
    }
  }

  // Get available orders - UPDATED to Map pattern
  Future<Map<String, dynamic>> getAvailableOrders() async {
    const endpoint = '/delivery-driver/pending-orders';
    try {
      final response = await ApiClient.dio.get(endpoint);

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        List<Order> orders = [];

        // ✅ Handle array response
        if (data is List) {
          for (var item in data) {
            if (item is Map<String, dynamic>) {
              try {
                orders.add(Order.fromJson(item));
              } catch (_) {}
            }
          }
          return {
            'success': true,
            'message_key': 'delivery.success.available_orders_fetched',
            'data': orders,
          };
        }
        // ✅ Handle object response
        else if (data is Map) {
          List<dynamic> ordersList;

          if (data.containsKey('data')) {
            ordersList = data['data'] ?? [];
          } else if (data.containsKey('orders')) {
            ordersList = data['orders'] ?? [];
          } else {
            ordersList = [];
          }

          for (var item in ordersList) {
            if (item is Map<String, dynamic>) {
              try {
                orders.add(Order.fromJson(item));
              } catch (_) {}
            }
          }

          return {
            'success': data['success'] ?? true,
            'message_key':
                data['message_key'] ??
                'delivery.success.available_orders_fetched',
            'data': orders,
          };
        }
        // ✅ Handle other cases
        else {
          return {
            'success': true,
            'message_key': 'delivery.success.available_orders_fetched',
            'data': [],
          };
        }
      } else {
        return {
          'success': false,
          'error_key': ErrorMapper.handleDioError(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              type: DioExceptionType.badResponse,
            ),
          ),
        };
      }
    } on DioException catch (e) {
      final errorKey = ErrorMapper.handleDioError(e);
      return {
        'success': false,
        'error_key': errorKey,
        'status_code': e.response?.statusCode,
        'data': e.response?.data,
      };
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (_) {
      return {'success': false, 'error_key': 'error.unknown'};
    }
  }

  // Accept order - UPDATED to Map pattern
  Future<Map<String, dynamic>> acceptOrder(int orderId, int userId) async {
    try {
      final response = await ApiClient.dio.post(
        '/delivery-driver/accept-order/$orderId',
        data: {'delivery_driver_id': userId},
      );

      if (response.statusCode == 200) {
        final dynamic data = response.data;

        if (data is Map) {
          final success =
              data['success'] == true || data['status'] == 'success';

          if (success) {
            return {
              'success': true,
              'message_key':
                  data['message_key'] ?? 'delivery.success.order_accepted',
              'data': data,
            };
          } else {
            return {
              'success': false,
              'error_key':
                  data['error_key'] ?? 'delivery.error.order_accept_failed',
              'data': data,
            };
          }
        } else {
          return {
            'success': true,
            'message_key': 'delivery.success.order_accepted',
            'data': {},
          };
        }
      } else {
        return {
          'success': false,
          'error_key': ErrorMapper.handleDioError(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              type: DioExceptionType.badResponse,
            ),
          ),
        };
      }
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
      return {'success': false, 'error_key': 'error.unknown'};
    }
  }

  // Get my orders - UPDATED to Map pattern (paginated)
  Future<Map<String, dynamic>> getMyOrders({
    int page = 1,
    int perPage = 10,
    bool chatInbox = false,
  }) async {
    const endpoint = '/delivery-driver/orders';
    try {
      final response = await ApiClient.dio.get(
        endpoint,
        queryParameters: {
          'page': page,
          'per_page': perPage,
          if (chatInbox) 'chat_inbox': 1,
        },
      );

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        List<Order> orders = [];
        bool hasMore = false;

        // ✅ Handle array response (legacy)
        if (data is List) {
          for (var item in data) {
            if (item is Map<String, dynamic>) {
              try {
                orders.add(Order.fromJson(item));
              } catch (e) {}
            }
          }
          return {
            'success': true,
            'message_key': 'delivery.success.my_orders_fetched',
            'data': orders,
            'has_more': false,
            'page': page,
          };
        }
        // ✅ Handle object response
        else if (data is Map) {
          List<dynamic> ordersList;

          if (data.containsKey('orders')) {
            ordersList = data['orders'] ?? [];
          } else if (data.containsKey('data')) {
            ordersList = data['data'] ?? [];
          } else {
            ordersList = [];
          }

          for (var item in ordersList) {
            if (item is Map<String, dynamic>) {
              try {
                orders.add(Order.fromJson(item));
              } catch (e) {}
            } else if (item is Map) {
              try {
                orders.add(Order.fromJson(Map<String, dynamic>.from(item)));
              } catch (e) {}
            }
          }

          final meta = data['meta'];
          if (meta is Map) {
            hasMore = meta['has_more'] == true;
          } else {
            hasMore = orders.length >= perPage;
          }

          return {
            'success': data['success'] ?? true,
            'message_key':
                data['message_key'] ?? 'delivery.success.my_orders_fetched',
            'data': orders,
            'has_more': hasMore,
            'page': page,
          };
        }
        // ✅ Handle other cases
        else {
          return {
            'success': true,
            'message_key': 'delivery.success.my_orders_fetched',
            'data': [],
            'has_more': false,
            'page': page,
          };
        }
      } else {
        return {
          'success': false,
          'error_key': ErrorMapper.handleDioError(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              type: DioExceptionType.badResponse,
            ),
          ),
          'has_more': false,
          'page': page,
        };
      }
    } on DioException catch (e) {
      final errorKey = ErrorMapper.handleDioError(e);
      return {'success': false, 'error_key': errorKey};
    } on SocketException {
      return {'success': false, 'error_key': 'error.no_internet'};
    } catch (e) {
      return {'success': false, 'error_key': 'error.unknown'};
    }
  }

  // Update order status - UPDATED to Map pattern
  Future<Map<String, dynamic>> updateOrderStatus(
    int orderId,
    OrderStatus status,
  ) async {
    try {
      final response = await ApiClient.dio.post(
        '/delivery-driver/deliver-order/$orderId',
        data: {'status': _statusToString(status)},
      );

      if (response.statusCode == 200) {
        final dynamic data = response.data;

        if (data is Map) {
          final success =
              data['success'] == true || data['status'] == 'success';

          if (success) {
            return {
              'success': true,
              'message_key':
                  data['message_key'] ?? 'delivery.success.status_updated',
              'data': data,
            };
          } else {
            return {
              'success': false,
              'error_key':
                  data['error_key'] ?? 'delivery.error.status_update_failed',
              'data': data,
            };
          }
        } else {
          return {
            'success': true,
            'message_key': 'delivery.success.status_updated',
            'data': {},
          };
        }
      } else {
        return {
          'success': false,
          'error_key': ErrorMapper.handleDioError(
            DioException(
              requestOptions: response.requestOptions,
              response: response,
              type: DioExceptionType.badResponse,
            ),
          ),
        };
      }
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
      return {'success': false, 'error_key': 'error.unknown'};
    }
  }

  Future<Map<String, dynamic>> toggleDeliveryManStatus(int userId) async {
    try {
      final response = await ApiClient.dio.put(
        '/delivery-driver/$userId/toggle-status',
      );

      if (response.statusCode == 200) {
        final data = response.data;

        // ✅ FIXED: Properly parse the response
        if (data is Map && data['success'] == true) {
          // The is_active might be in data['data']
          final responseData = data['data'] as Map<String, dynamic>?;

          // Handle different response formats
          bool isActive = false;

          if (responseData != null) {
            // Check for is_active in the nested data
            if (responseData['is_active'] != null) {
              isActive =
                  responseData['is_active'] == true ||
                  responseData['is_active'] == 1;
            }
          } else if (data['is_active'] != null) {
            // Check for is_active in the root
            isActive = data['is_active'] == true || data['is_active'] == 1;
          }

          return {
            'success': true,
            'data': isActive, // ✅ Now returns the correct boolean
            'message_key':
                data['message_key'] ?? 'delivery_driver.success.status_toggled',
          };
        }

        return {
          'success': false,
          'error_key': 'delivery.status_toggle_failed',
          'data': false,
        };
      } else {
        // Handle specific status codes
        if (response.statusCode == 404) {
          return {
            'success': false,
            'error_key': 'delivery.driver_not_found',
            'data': false,
          };
        } else if (response.statusCode == 401) {
          return {
            'success': false,
            'error_key': 'auth.unauthenticated',
            'data': false,
          };
        } else if (response.statusCode == 403) {
          return {
            'success': false,
            'error_key': 'delivery.no_permission',
            'data': false,
          };
        } else {
          return {
            'success': false,
            'error_key': 'delivery.status_toggle_failed',
            'data': false,
          };
        }
      }
    } on DioException catch (dioError) {
      // Handle Dio-specific errors
      if (dioError.response?.statusCode == 404) {
        return {
          'success': false,
          'error_key': 'delivery.driver_not_found',
          'data': false,
        };
      }

      return {
        'success': false,
        'error_key': ErrorMapper.handleDioError(dioError),
        'data': false,
      };
    } catch (e) {
      return {
        'success': false,
        'error_key': ErrorMapper.handleGenericError(e),
        'data': false,
      };
    }
  }

  String _statusToString(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return 'pending';
      case OrderStatus.accepted:
        return 'accepted';
      case OrderStatus.delivered:
        return 'delivered';
      case OrderStatus.cancelled:
        return 'cancelled';
    }
  }
}
