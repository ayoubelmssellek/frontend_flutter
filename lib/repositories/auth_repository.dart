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
  try {
    final data = {
      'firebase_uid': firebaseUid,
      'purpose': purpose,
      'phone': phone,
      if (userId != null) 'user_id': userId,
      if (oldPhone != null) 'old_phone': oldPhone,
    };


    final res = await ApiClient.dio.post(
      '/verify-firebase-token',
      data: data,
    );

    return {
      'success': true,
      'message_key': res.data['message_key'] ?? 'auth.success.verification_completed',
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