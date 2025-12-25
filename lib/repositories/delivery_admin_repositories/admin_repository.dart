// repositories/admin_repository.dart
import 'dart:io';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/models/delivery_driver_stats_model.dart';
import '../../models/delivery_man_model.dart';

class AdminRepository {
  // Get pending delivery men (those who registered but not approved)
  Future<Map<String, dynamic>> getPendingDeliveryMen() async {
    try {
      await ApiClient.setAuthHeader();
      final response = await ApiClient.dio.get('/admin/pending-delivery-men');

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        List<DeliveryMan> deliveryMen = [];
        
        // ✅ Handle array response
        if (data is List) {
          for (var item in data) {
            if (item is Map<String, dynamic>) {
              try {
                deliveryMen.add(DeliveryMan.fromJson(item));
              } catch (e) {
                print('⚠️ Error parsing delivery man: $e');
              }
            }
          }
          return {
            'success': true,
            'message_key': 'admin.success.pending_drivers_fetched',
            'data': deliveryMen,
          };
        } 
        // ✅ Handle object response
        else if (data is Map) {
          List<dynamic> deliveryMenList;
          
          if (data.containsKey('data')) {
            deliveryMenList = data['data'] ?? [];
          } else {
            deliveryMenList = [];
          }
          
          for (var item in deliveryMenList) {
            if (item is Map<String, dynamic>) {
              try {
                deliveryMen.add(DeliveryMan.fromJson(item));
              } catch (e) {
                print('⚠️ Error parsing delivery man: $e');
              }
            }
          }
          
          return {
            'success': data['success'] ?? true,
            'message_key': data['message_key'] ?? 'admin.success.pending_drivers_fetched',
            'data': deliveryMen,
          };
        }
        // ✅ Handle other cases
        else {
          return {
            'success': true,
            'message_key': 'admin.success.pending_drivers_fetched',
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
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false, 
        'error_key': 'error.unknown',
      };
    }
  }

  // Get approved delivery men - UPDATED to same pattern
  Future<Map<String, dynamic>> getApprovedDeliveryMen() async {
    try {
      await ApiClient.setAuthHeader();
      final response = await ApiClient.dio.get('/admin/approved-delivery-men');

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        List<DeliveryMan> deliveryMen = [];
        
        // ✅ Handle array response
        if (data is List) {
          for (var item in data) {
            if (item is Map<String, dynamic>) {
              try {
                deliveryMen.add(DeliveryMan.fromJson(item));
              } catch (e) {
                print('⚠️ Error parsing delivery man: $e');
              }
            }
          }
          return {
            'success': true,
            'message_key': 'admin.success.approved_drivers_fetched',
            'data': deliveryMen,
          };
        } 
        // ✅ Handle object response
        else if (data is Map) {
          List<dynamic> deliveryMenList;
          
          if (data.containsKey('data')) {
            deliveryMenList = data['data'] ?? [];
          } else {
            deliveryMenList = [];
          }
          
          for (var item in deliveryMenList) {
            if (item is Map<String, dynamic>) {
              try {
                deliveryMen.add(DeliveryMan.fromJson(item));
              } catch (e) {
                print('⚠️ Error parsing delivery man: $e');
              }
            }
          }
          
          return {
            'success': data['success'] ?? true,
            'message_key': data['message_key'] ?? 'admin.success.approved_drivers_fetched',
            'data': deliveryMen,
          };
        }
        // ✅ Handle other cases
        else {
          return {
            'success': true,
            'message_key': 'admin.success.approved_drivers_fetched',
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
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false, 
        'error_key': 'error.unknown',
      };
    }
  }

  // Approve a delivery man - UPDATED to same pattern
  Future<Map<String, dynamic>> approveDeliveryMan(int deliveryManId) async {
    try {
      await ApiClient.setAuthHeader();
      final response = await ApiClient.dio.put(
        '/admin/approve-delivery-man/$deliveryManId',
      );

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        
        if (data is Map) {
          final success = data['status'] == 'success' || data['success'] == true;
          
          if (success) {
            return {
              'success': true,
              'message_key': data['message_key'] ?? 'admin.success.driver_approved',
              'data': data,
            };
          } else {
            return {
              'success': false,
              'error_key': data['error_key'] ?? 'admin.errors.approve_failed',
              'data': data,
            };
          }
        } else {
          return {
            'success': true,
            'message_key': 'admin.success.driver_approved',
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
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false, 
        'error_key': 'error.unknown',
      };
    }
  }

  // Reject a delivery man - UPDATED to same pattern
  Future<Map<String, dynamic>> rejectDeliveryMan(int deliveryManId) async {
    try {
      await ApiClient.setAuthHeader();
      final response = await ApiClient.dio.put(
        '/admin/reject-delivery-man/$deliveryManId',
      );

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        
        if (data is Map) {
          final success = data['status'] == 'success' || data['success'] == true;
          
          if (success) {
            return {
              'success': true,
              'message_key': data['message_key'] ?? 'admin.success.driver_rejected',
              'data': data,
            };
          } else {
            return {
              'success': false,
              'error_key': data['error_key'] ?? 'admin.errors.reject_failed',
              'data': data,
            };
          }
        } else {
          return {
            'success': true,
            'message_key': 'admin.success.driver_rejected',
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
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false, 
        'error_key': 'error.unknown',
      };
    }
  }

  // Get delivery man statistics - UPDATED to same pattern
  Future<Map<String, dynamic>> getDeliveryManStats() async {
    try {
      await ApiClient.setAuthHeader();
      final response = await ApiClient.dio.get('/admin/delivery-men/statistics');

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        
        if (data is Map) {
          final stats = {
            'total': data['total_drivers'] ?? 0,
            'approved': data['approved_drivers'] ?? 0,
            'pending': data['pending_drivers'] ?? 0,
            'rejected': data['rejected_drivers'] ?? 0,
          };

          return {
            'success': true,
            'message_key': data['message_key'] ?? 'admin.success.stats_fetched',
            'data': stats,
          };
        } else {
          return {
            'success': false,
            'error_key': 'admin.errors.invalid_response',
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
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false, 
        'error_key': 'error.unknown',
      };
    }
  }

  // Get delivery driver stats by ID - UPDATED to same pattern
  Future<Map<String, dynamic>> getDeliveryDriverStatsById(int driverId) async {
    try {
      await ApiClient.setAuthHeader();
      final response = await ApiClient.dio.get('/admin/delivery-driver-stats/$driverId');

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        
        if (data is Map) {
          DeliveryDriverStats? stats;
          
          if (data.containsKey('data') && data['data'] is Map) {
            stats = DeliveryDriverStats.fromJson(data['data'] as Map<String, dynamic>);
          } else if (data.containsKey('driver_id')) {
            stats = DeliveryDriverStats.fromJson(data as Map<String, dynamic>);
          }
          
          if (stats != null) {
            return {
              'success': true,
              'message_key': data['message_key'] ?? 'admin.success.driver_stats_fetched',
              'data': stats,
            };
          } else {
            return {
              'success': false,
              'error_key': 'admin.errors.invalid_response',
            };
          }
        } else {
          return {
            'success': false,
            'error_key': 'admin.errors.invalid_response',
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
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false, 
        'error_key': 'error.unknown',
      };
    }
  }

  // Update delivery driver avg rating - UPDATED to same pattern
  Future<Map<String, dynamic>> updateDeliveryDriverAvgRating(int driverId, double avgRating) async {
    try {
      var formData = FormData();
      formData.fields.add(MapEntry('_method', 'PUT'));
      formData.fields.add(MapEntry('avg_rating', avgRating.toString()));

      final response = await ApiClient.dio.post(
        '/admin/update-delivery-driver-avg-rating/$driverId',
        data: formData,
      );
      
      if (response.statusCode == 200) {
        final dynamic data = response.data;
        
        if (data is Map) {
          final success = data['status'] == 'success' || data['success'] == true;
          
          if (success) {
            return {
              'success': true,
              'message_key': data['message_key'] ?? 'admin.success.rating_updated',
              'data': data,
            };
          } else {
            return {
              'success': false,
              'error_key': data['error_key'] ?? 'admin.errors.rating_update_failed',
              'data': data,
            };
          }
        } else {
          return {
            'success': true,
            'message_key': 'admin.success.rating_updated',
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
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false, 
        'error_key': 'error.unknown',
      };
    }
  }

  // Update driver status - UPDATED to same pattern
  Future<Map<String, dynamic>> updateDriverStatus(int driverId, String status) async {
    try {
      await ApiClient.setAuthHeader();
      final response = await ApiClient.dio.put(
        '/admin/delivery-drivers/$driverId/update-status',
        data: {'status': status},
      );

      if (response.statusCode == 200) {
        final dynamic data = response.data;
        
        if (data is Map) {
          final success = data['status'] == 'success' || data['success'] == true;
          
          if (success) {
            return {
              'success': true,
              'message_key': data['message_key'] ?? 'admin.success.status_updated',
              'data': data,
            };
          } else {
            return {
              'success': false,
              'error_key': data['error_key'] ?? 'admin.errors.status_update_failed',
              'data': data,
            };
          }
        } else {
          return {
            'success': true,
            'message_key': 'admin.success.status_updated',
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
      };
    } on SocketException {
      return {
        'success': false, 
        'error_key': 'error.no_internet',
      };
    } catch (e) {
      return {
        'success': false, 
        'error_key': 'error.unknown',
      };
    }
  }
}