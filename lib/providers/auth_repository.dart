// ignore_for_file: empty_catches

import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/secure_storage.dart';

class AuthRepository {
  final FlutterSecureStorage storage = const FlutterSecureStorage();

Future<Map<String, dynamic>> login(String phone, String password) async {
  try {
    final res = await ApiClient.dio.post(
      '/login',
      data: {
        'number_phone': phone,
        'password': password,
      },
    );

    final data = res.data;
    final token = data['token'];

    if (token == null) {
      return {
        'success': false, 
        'error_key': 'auth.errors.no_token',
      };
    }

    await SecureStorage.setToken(token);
    await ApiClient.setAuthHeader();

    return {
      'success': true,
      'message_key': data['message_key'] ?? 'auth.success.login',
      'token': token,
      'user': data['user'],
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

Future<Map<String, dynamic>> registerClient({
  required String name,
  required String phone,
  required String password,
  required String passwordConfirmation,
  required String firebaseUid,
}) async {
  try {
    
    final res = await ApiClient.dio.post(
      '/client-register',
      data: {
        'name': name,
        'number_phone': phone,
        'password': password,
        'password_confirmation': passwordConfirmation,
        'firebase_uid': firebaseUid,
      },
    );

    final data = res.data;
    
    if (data == null) {
      return {
        'success': false, 
        'error_key': 'error.no_response',
      };
    }

    final token = data['token'] ?? data['access_token'];
    
    if (token == null) {
      return {
        'success': false, 
        'error_key': data['error_key'] ?? 'auth.errors.no_token',
      };
    }

    await SecureStorage.setToken(token);
    await ApiClient.setAuthHeader();
    
    return {
      'success': true,
      'message_key': data['message_key'] ?? 'auth.success.register',
      'token': token,
      'user': data['user'] ?? data['data'] ?? {},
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

Future<Map<String, dynamic>> registerDeliveryDriverWithFirebase({
  required String name,
  required String phone,
  required String password,
  required String passwordConfirmation,
  required String firebaseUid,
  File? avatar,
}) async {
  try {
    
    final formData = FormData.fromMap({
      'name': name,
      'number_phone': phone,
      'password': password,
      'password_confirmation': passwordConfirmation,
      'firebase_uid': firebaseUid,
    });

    if (avatar != null) {
      try {
        if (await avatar.exists()) {
          formData.files.add(MapEntry(
            'avatar',
            await MultipartFile.fromFile(
              avatar.path,
              filename: 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
            ),
          ));
        } else {
        }
      } catch (e) {
      }
    }

    final res = await ApiClient.dio.post(
      '/delivery-driver-register',
      data: formData,
    );
    
    final data = res.data;
    
    if (data['success'] == true) {
      final token = data['token']?.toString();
      
      if (token == null || token.isEmpty) {
        return {
          'success': false, 
          'error_key': data['error_key'] ?? 'auth.errors.no_token',
        };
      }

      await SecureStorage.setToken(token);
      await ApiClient.setAuthHeader();

      return {
        'success': true, 
        'message_key': data['message_key'] ?? 'auth.success.delivery_register',
        'user': data['user'] ?? {},
        'token': token,
      };
    } else {
      return {
        'success': false,
        'error_key': data['error_key'] ?? data['message_key'] ?? 'auth.errors.register_failed',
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
      'error_key': ErrorMapper.handleGenericError(e),
    };
  }
}

Future<Map<String, dynamic>> getCurrentUser() async {
  try {
    await ApiClient.setAuthHeader();
    final res = await ApiClient.dio.get('/me');

    if (res.data != null) {
      return {
        'success': true,
        'message_key': 'auth.success.user_fetched',
        'data': res.data,
      };
    } else {
      return {
        'success': false, 
        'error_key': 'auth.errors.user_not_found',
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
      'error_key': ErrorMapper.handleGenericError(e),
    };
  }
}

Future<Map<String, dynamic>> updateFcmToken(String fcmToken) async {
  try {
    final res = await ApiClient.dio.post(
      '/update-fcm-token',
      data: {'fcm_token': fcmToken},
    );
    
    final data = res.data;
    return {
      'success': data['success'] ?? true,
      'message_key': data['message_key'] ?? 'auth.success.fcm_updated',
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

Future<Map<String, dynamic>> logout() async {
  try {
    await ApiClient.dio.post('/logout');
  } on DioException catch (e) {
    // Continue with local cleanup
  } catch (e) {
    // Continue with local cleanup
  }

  await storage.delete(key: 'token');
  await SecureStorage.deleteToken();
  ApiClient.clearAuthHeader();
  
  return {
    'success': true,
    'message_key': 'auth.success.logout',
  };
}

Future<Map<String, dynamic>> getBusinessTypes() async {
  try {
    final res = await ApiClient.dio.get('/business-types');
    return {
      'success': true,
      'message_key': 'auth.success.business_types_fetched',
      'data': res.data,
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

   
 
Future<Map<String, dynamic>> getBusinessOwners() async {
  try {
    final res = await ApiClient.dio.get('/business-owners');
    
    return {
      'success': true,
      'message_key': 'auth.success.business_owners_fetched',
      'data': res.data,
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


Future<Map<String, dynamic>> getBusinessProducts(String businessId) async {
  try {
    final res = await ApiClient.dio.get('/business/$businessId/products');
    final responseData = res.data as Map<String, dynamic>;
    
    return {
      'success': responseData['success'] ?? true,
      'message_key': responseData['message_key'] ?? 'auth.success.products_fetched',
      'data': responseData['data'] as List<dynamic>,  // Just the products array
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

Future<Map<String, dynamic>> forgotPassword(String phoneNumber) async {
  try {
    final res = await ApiClient.dio.post(
      '/forgot-password',
      data: {'number_phone': phoneNumber},
    );

    final data = res.data;
    return {
      'success': true,
      'message_key': data['message_key'] ?? 'auth.success.otp_sent',
      'user_id': data['user_id'],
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

Future<Map<String, dynamic>> resetPassword({
  required int userId,
  required String newPassword,
  required String passwordConfirmation,
}) async {
  try {
    final res = await ApiClient.dio.post(
      '/reset-password',
      data: {
        'user_id': userId,
        'new_password': newPassword,
        'new_password_confirmation': passwordConfirmation,
      },
    );

    final data = res.data;
    return {
      'success': true,
      'message_key': data['message_key'] ?? 'auth.success.password_reset',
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

Future<Map<String, dynamic>> updateProfile({
  String? name,
  File? avatar,
}) async {
  try {
    var formData = FormData();
    formData.fields.add(MapEntry('_method', 'PUT'));
    
    if (name != null && name.trim().isNotEmpty) {
      formData.fields.add(MapEntry('name', name.trim()));
    }

    if (avatar != null) {
      String fileName = avatar.path.split('/').last;
      formData.files.add(MapEntry(
        'avatar',
        await MultipartFile.fromFile(avatar.path, filename: fileName),
      ));
    }

    final res = await ApiClient.dio.post(
      '/update-profile',
      data: formData,
      options: Options(headers: {'Content-Type': 'multipart/form-data'}),
    );      
    
    final data = res.data;
    Map<String, dynamic> userData = {};
    
    if (data is Map<String, dynamic>) {
      if (data['user'] != null) {
        userData = Map<String, dynamic>.from(data['user']);
      } else if (data['data'] != null) {
        userData = Map<String, dynamic>.from(data['data']);
      } else {
        userData = Map<String, dynamic>.from(data);
        userData.remove('success');
        userData.remove('message');
        userData.remove('message_key');
        userData.remove('error_key');
      }
    }
    
    return {
      'success': true,
      'message_key': data['message_key'] ?? 'auth.success.profile_updated',
      'data': userData,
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

Future<Map<String, dynamic>> updateDeliveryProfile({
  required String name,
  File? avatar,
}) async {
  try {
    var formData = FormData();
    formData.fields.add(MapEntry('_method', 'PUT'));
    formData.fields.add(MapEntry('name', name.trim()));

    if (avatar != null) {
      String fileName = avatar.path.split('/').last;
      formData.files.add(MapEntry(
        'avatar',
        await MultipartFile.fromFile(avatar.path, filename: fileName),
      ));
    }

    final res = await ApiClient.dio.post(
      '/update-profile',
      data: formData,
      options: Options(headers: {'Content-Type': 'multipart/form-data'}),
    );
    
    final data = res.data;
    Map<String, dynamic> userData = {};
    
    if (data is Map<String, dynamic>) {
      if (data['user'] != null) {
        userData = Map<String, dynamic>.from(data['user']);
      } else if (data['data'] != null) {
        userData = Map<String, dynamic>.from(data['data']);
      } else {
        userData = Map<String, dynamic>.from(data);
        userData.remove('success');
        userData.remove('message');
        userData.remove('message_key');
        userData.remove('error_key');
      }
    }
    
    return {
      'success': true,
      'message_key': data['message_key'] ?? 'auth.success.profile_updated',
      'data': userData,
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

Future<Map<String, dynamic>> changePassword({
  required String currentPassword,
  required String newPassword,
  required String confirmPassword,
}) async {
  try {      
    final data = {
      'current_password': currentPassword,
      'new_password': newPassword,
      'new_password_confirmation': confirmPassword,
    };

    final res = await ApiClient.dio.post(
      '/change-password',
      data: data,
    );
    
    return {
      'success': true,
      'message_key': res.data['message_key'] ?? 'auth.success.password_changed',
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

// Future<Map<String, dynamic>> changePhoneNumber({
//   required String phoneNumber,
// }) async {
//   try {      
//     final data = {
//       'new_number_phone': phoneNumber,
//     };

//     final res = await ApiClient.dio.post(
//       '/change-number-phone',
//       data: data,
//     );
    
//     return {
//       'success': true,
//       'message_key': res.data['message_key'] ?? 'auth.success.otp_sent',
//       'verification_required': true,
//     };
//   } on DioException catch (e) {
//     return {
//       'success': false,
//       'error_key': ErrorMapper.handleDioError(e),
//     };
//   } on SocketException {
//     return {
//       'success': false, 
//       'error_key': 'error.no_internet',
//     };
//   } catch (e) {
//     return {
//       'success': false, 
//       'error_key': ErrorMapper.handleGenericError(e),
//     };
//   }
// }

Future<Map<String, dynamic>> storeClientSubmission({
  required String storeName,
}) async {
  try {      
    final data = {
      'description': storeName,
    };

    final res = await ApiClient.dio.post(
      '/feature-request',
      data: data,
    );
    
    return {
      'success': true,
      'message_key': res.data['message_key'] ?? 'auth.success.store_submitted',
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
// Add this to your auth_repository.dart
Future<Map<String, dynamic>> deactivateAccount({required String reason}) async {
  try {      
    final res = await ApiClient.dio.post(
      '/deactivate-account',  // or '/account/deactivate'
      data: {
        'reason': reason,
        // Optional: You can also send a timestamp for when to delete
        'deactivation_date': DateTime.now().toIso8601String(),
      },
    );
  await storage.delete(key: 'token');
  await SecureStorage.deleteToken();
  ApiClient.clearAuthHeader();
    
    return {
      'success': true,
      'message_key': res.data['message_key'] ?? 'deactivate_account.success_message',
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


Future<Map<String, dynamic>> verifyFirebaseToken({
  required String firebaseUid,
  required String purpose,
  required String phone,
  int? userId,
  String? oldPhone,
}) async {
  // 🟢 START - Log input parameters
  print('\n═══════════════════════════════════════');
  print('🚀 VERIFY FIREBASE TOKEN - START');
  print('═══════════════════════════════════════');
  print('📥 Input Parameters:');
  print('  - firebase_uid: $firebaseUid');
  print('  - purpose: $purpose');
  print('  - phone: $phone');
  print('  - user_id: ${userId ?? "null"}');
  print('  - old_phone: ${oldPhone ?? "null"}');
  
  try {
    // Prepare request data
    final data = {
      'firebase_uid': firebaseUid,
      'purpose': purpose,
      'phone': phone,
      if (userId != null) 'user_id': userId,
      if (oldPhone != null) 'old_phone': oldPhone,
    };

    print('\n📤 Request Data:');
    print('  $data');
    print('\n🌐 Making API call to: /verify-firebase-token');
    print('  Method: POST');
    
    // Make the API call
    final res = await ApiClient.dio.post(
      '/verify-firebase-token',
      data: data,
    );

    // 🟢 SUCCESS - Log response
    print('\n✅ API CALL SUCCESSFUL');
    print('  Status Code: ${res.statusCode}');
    print('\n📨 Full Response Data:');
    print('  $res.data');
    
    // Check if response data is a Map
    if (res.data is! Map) {
      print('\n⚠️ WARNING: Response data is not a Map!');
      print('  Type: ${res.data.runtimeType}');
      print('  Value: $res.data');
    }
    
    // Extract message_key
    final messageKey = res.data['message_key'] ?? 'auth.success.verification_completed';
    print('\n🔑 Message Key: $messageKey');
    
    // Check for user_id in response
    if (res.data['user_id'] != null) {
      print('👤 User ID from response: ${res.data['user_id']}');
    }
    
    // Check for data object
    if (res.data['data'] != null) {
      print('📦 Data object present: ${res.data['data']}');
    }
    
    final result = {
      'success': true,
      'message_key': messageKey,
      'data': res.data,
    };
    
    print('\n📦 Final Result:');
    print('  success: ${result['success']}');
    print('  message_key: ${result['message_key']}');
    print('  data: ${result['data']}');
    print('═══════════════════════════════════════');
    print('✅ VERIFY FIREBASE TOKEN - SUCCESS\n');
    
    return result;
    
  } on DioException catch (e) {
    // 🔴 DIO ERROR - Detailed logging
    print('\n═══════════════════════════════════════');
    print('❌ DIO EXCEPTION CAUGHT');
    print('═══════════════════════════════════════');
    
    print('🔴 Error Type: ${e.type}');
    print('🔴 Error Message: ${e.message}');
    
    if (e.response != null) {
      print('\n📨 Error Response Details:');
      print('  Status Code: ${e.response?.statusCode}');
      print('  Status Message: ${e.response?.statusMessage}');
      
      print('\n📦 Response Data:');
      print('  ${e.response?.data}');
      
      // Try to extract error_key from response
      if (e.response?.data is Map) {
        final responseData = e.response?.data as Map;
        if (responseData.containsKey('error_key')) {
          print('\n🔑 Error Key from API: ${responseData['error_key']}');
        }
        if (responseData.containsKey('message')) {
          print('💬 Message from API: ${responseData['message']}');
        }
        if (responseData.containsKey('error')) {
          print('❗ Error from API: ${responseData['error']}');
        }
      }
      
      print('\n📋 Response Headers:');
      e.response?.headers.forEach((key, values) {
        print('  $key: $values');
      });
    } else {
      print('\n⚠️ No response received from server');
      print('  This usually means:');
      print('  ✗ Network timeout');
      print('  ✗ Server not reachable');
      print('  ✗ Connection refused');
      print('  ✗ DNS lookup failed');
    }
    
    // Check the specific DioException type
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
        print('\n⏱️ Connection Timeout');
        break;
      case DioExceptionType.sendTimeout:
        print('\n⏱️ Send Timeout');
        break;
      case DioExceptionType.receiveTimeout:
        print('\n⏱️ Receive Timeout');
        break;
      case DioExceptionType.badResponse:
        print('\n📛 Bad Response (${e.response?.statusCode})');
        break;
      case DioExceptionType.cancel:
        print('\n🚫 Request Cancelled');
        break;
      case DioExceptionType.connectionError:
        print('\n🔌 Connection Error');
        break;
      case DioExceptionType.badCertificate:
        print('\n🔒 Bad Certificate');
        break;
      case DioExceptionType.unknown:
        print('\n❓ Unknown Error');
        break;
    }
    
    final errorKey = ErrorMapper.handleDioError(e);
    print('\n🔑 Mapped Error Key: $errorKey');
    
    final result = {
      'success': false,
      'error_key': errorKey,
    };
    
    print('\n📦 Final Error Result:');
    print('  success: ${result['success']}');
    print('  error_key: ${result['error_key']}');
    print('═══════════════════════════════════════\n');
    
    return result;
    
  } on SocketException catch (e) {
    // 🔴 SOCKET ERROR - No internet connection
    print('\n═══════════════════════════════════════');
    print('❌ SOCKET EXCEPTION - NO INTERNET');
    print('═══════════════════════════════════════');
    print('🔴 Error: $e');
    print('🔴 Message: ${e.message}');
    print('🔴 Address: ${e.address?.toString() ?? "N/A"}');
    print('🔴 Port: ${e.port ?? "N/A"}');
    print('🔴 OS Error: ${e.osError?.toString() ?? "N/A"}');
    
    final result = {
      'success': false, 
      'error_key': 'error.no_internet',
    };
    
    print('\n📦 Final Error Result:');
    print('  success: ${result['success']}');
    print('  error_key: ${result['error_key']}');
    print('═══════════════════════════════════════\n');
    
    return result;
    
  } catch (e, stackTrace) {
    // 🔴 GENERIC ERROR - Unknown error
    print('\n═══════════════════════════════════════');
    print('❌ GENERIC EXCEPTION CAUGHT');
    print('═══════════════════════════════════════');
    print('🔴 Error Type: ${e.runtimeType}');
    print('🔴 Error: $e');
    
    print('\n📚 Stack Trace:');
    print(stackTrace.toString());
    
    final errorKey = ErrorMapper.handleGenericError(e);
    print('\n🔑 Mapped Error Key: $errorKey');
    
    final result = {
      'success': false, 
      'error_key': errorKey,
    };
    
    print('\n📦 Final Error Result:');
    print('  success: ${result['success']}');
    print('  error_key: ${result['error_key']}');
    print('═══════════════════════════════════════\n');
    
    return result;
  }
}
Future<Map<String, dynamic>> checkPhoneExists(String phoneNumber) async {
  try {
    final res = await ApiClient.dio.post(
      '/check-phone',
      data: {'number_phone': phoneNumber},
    );

    final data = res.data;
    return {
      'success': true,
      'exists': data['exists'] ?? false,
      'message_key': data['message_key'],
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