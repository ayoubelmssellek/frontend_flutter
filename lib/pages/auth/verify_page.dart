// ignore_for_file: empty_catches

import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/pages/delivery/not_approved_page.dart';
import 'package:food_app/pages/delivery_admin_pages/admin_home_page.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/pages/auth/reset_password_page.dart';
import 'package:food_app/core/message_handler.dart'; // 🔥 ADDED
import 'package:food_app/core/error_mapper.dart'; // 🔥 ADDED
import 'package:easy_localization/easy_localization.dart'; // 🔥 ADDED for tr()

class VerifyPage extends ConsumerStatefulWidget {
  final String flowType;
  final String phoneNumber;
  final Map<String, dynamic>? registrationData;
  final String? oldPhoneNumber;
  final int? userId;
  final String? userRole;

  const VerifyPage({
    super.key,
    required this.flowType,
    required this.phoneNumber,
    this.registrationData,
    this.oldPhoneNumber,
    this.userId,  
    this.userRole,
  });

  @override
  ConsumerState<VerifyPage> createState() => _VerifyPageState();
}

class _VerifyPageState extends ConsumerState<VerifyPage> {
  final TextEditingController _otpController = TextEditingController();
  final FocusNode _otpFocusNode = FocusNode();

  Timer? _countdownTimer;
  int _countdown = 60;
  bool _isLoading = false;
  bool _isResending = false;
  String? _errorMessage;
  bool _isFirebaseBlocked = false;
  int _blockTimeRemaining = 86400; // 24 hours in seconds

  @override
  void initState() {
    super.initState();
    _startCountdown();
    _otpFocusNode.requestFocus();
    
    
    // Check verification state first
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        // Check if Firebase is blocked from previous attempts
        await _checkFirebaseBlockStatus();
        
        // Only clear data for new registration flows, NOT for verification
        // When coming from registration page, the state should already be set
        // by the sendOTP call in the registration page
        
        // For other flows, check if we need to send OTP
        if (widget.flowType == 'forgot_password' || widget.flowType == 'change_phone') {
          // Check if verification is already in progress
          final isVerificationInProgress = await FirebaseAuthService.isVerificationInProgress();
          if (!isVerificationInProgress) {
            // We need to send OTP for these flows
            await _sendInitialOTP();
          } else {
          }
        }
      } catch (e) {
      }
    });
  }

  Future<void> _sendInitialOTP() async {
    try {
      
      // Format phone for Firebase
      String formattedPhone;
      final cleanPhone = widget.phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
      
      if (cleanPhone.startsWith('0') && cleanPhone.length == 10) {
        formattedPhone = '+212${cleanPhone.substring(1)}';
      } else if (cleanPhone.length == 9) {
        formattedPhone = '+212$cleanPhone';
      } else if (cleanPhone.startsWith('212') && cleanPhone.length == 12) {
        formattedPhone = '+$cleanPhone';
      } else {
        formattedPhone = '+212$cleanPhone';
      }
      
      await FirebaseAuthService.sendOTP(phoneNumber: formattedPhone);
    } catch (e) {
      
      // 🔥 UPDATED: استخدام النظام الجديد
      if (mounted) {
        MessageHandler.showMessage(context, 'error.otp_send_failed');
      }
    }
  }

  Future<void> _checkFirebaseBlockStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final blockedUntil = prefs.getInt('firebase_blocked_until');
    
    if (blockedUntil != null) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now < blockedUntil) {
        if (mounted) {
          setState(() {
            _isFirebaseBlocked = true;
            _blockTimeRemaining = ((blockedUntil - now) ~/ 1000);
          });
        }
        _startBlockCountdown();
      } else {
        await prefs.remove('firebase_blocked_until');
      }
    }
  }

  void _startBlockCountdown() {
    Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_blockTimeRemaining > 0) {
        setState(() => _blockTimeRemaining--);
      } else {
        timer.cancel();
        setState(() => _isFirebaseBlocked = false);
        SharedPreferences.getInstance().then((prefs) {
          prefs.remove('firebase_blocked_until');
        });
      }
    });
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdown = 60;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_countdown > 0) {
        setState(() => _countdown--);
      } else {
        timer.cancel();
      }
    });
  }

  void _onOtpChanged(String value) {
    setState(() => _errorMessage = null);
    
    final cleanValue = value.replaceAll(RegExp(r'[^0-9]'), '');
    
    if (cleanValue != value) {
      _otpController.text = cleanValue;
      _otpController.selection = TextSelection.collapsed(offset: cleanValue.length);
    }
    
    if (cleanValue.length == 6) {
      Future.delayed(const Duration(milliseconds: 300), () {
        _verifyCode();
      });
    }
  }

Future<void> _verifyCode() async {
  if (_isFirebaseBlocked) {
    // final hours = _blockTimeRemaining ~/ 3600;
    // final minutes = (_blockTimeRemaining % 3600) ~/ 60;
    // 🔥 UPDATED: استخدام النظام الجديد
    if (mounted) {
      MessageHandler.showMessage(context, 'error.firebase_blocked');
    }
    return;
  }

  final String code = _otpController.text.trim();
  
  if (code.isEmpty) {
    setState(() => _errorMessage = tr('verify.errors.enter_code'));
    _otpFocusNode.requestFocus();
    return;
  }
  
  if (code.length != 6) {
    setState(() => _errorMessage = tr('verify.errors.code_length'));
    _otpFocusNode.requestFocus();
    return;
  }

  if (!RegExp(r'^[0-9]{6}$').hasMatch(code)) {
    setState(() => _errorMessage = tr('verify.errors.code_numbers_only'));
    _otpFocusNode.requestFocus();
    return;
  }

  setState(() {
    _isLoading = true;
    _errorMessage = null;
  });

  try {

    // Step 1: Verify OTP with Firebase
    final userCredential = await FirebaseAuthService.verifyOTP(code);

    
    // Step 2: Get Firebase UID
    final firebaseUid = FirebaseAuthService.getFirebaseUid();
    
    if (firebaseUid == null) {
      throw Exception(tr('verify.errors.firebase_uid_failed'));
    }
    
    // Step 3: Verify the user is actually authenticated
    final currentUser = FirebaseAuthService.getCurrentUser();
    if (currentUser == null) {
      throw Exception(tr('verify.errors.firebase_not_logged_in'));
    }
    
    
    // Step 4: Handle different flows
    switch (widget.flowType) {
      case 'client_register':
        await _completeClientRegistration(firebaseUid);
        break;
        
      case 'driver_register':
        await _completeDriverRegistration(firebaseUid);
        break;
        
      case 'forgot_password':
        await _handleForgotPassword(firebaseUid);
        break;
        
      case 'change_phone':
        await _handlePhoneChange(firebaseUid);
        break;
        
      default:
        // 🔥 UPDATED: استخدام النظام الجديد
        if (mounted) {
          MessageHandler.showMessage(context, 'error.unknown_flow');
        }
    }
  } on FirebaseAuthException catch (e) {
    
    // 🔥 UPDATED: استخدام FirebaseAuthService.getFirebaseErrorKey مباشرة
    if (mounted) {
      MessageHandler.showMessage(context, FirebaseAuthService.getFirebaseErrorKey(e));
    }
    
  } catch (e) {
    
    // 🔥 UPDATED: استخدام النظام الجديد
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}

Future<void> _completeClientRegistration(String firebaseUid) async {
  try {
    final registrationData = widget.registrationData;
    
    if (registrationData == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.registration_data_missing');
      }
      return;
    }
    
    final Map<String, dynamic> requestData = {
      'name': registrationData['name'] ?? '',
      'phone': registrationData['phone'] ?? '',
      'password': registrationData['password'] ?? '',
      'password_confirmation': registrationData['password_confirmation'] ?? '',
      'firebase_uid': firebaseUid,
    };

    
    // 🔥 Step 1: Register client
    final result = await ref.read(registerClientProvider(requestData).future);
    
    // 🔥 Step 2: Handle ERROR response (NO token error check)
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
      
      // ✅ Just show the error - NO token error handling needed
      if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      }
      return;
    }

    // 🔥 Step 3: Clear old data and set NEW token
    await _clearOldUserData();
    
    final token = result['token'];
    if (token != null) {
      await SecureStorage.setToken(token.toString());
      await ApiClient.setAuthHeader();
    }
    
    // 🔥 Step 4: Set auth state
    ref.read(authStateProvider.notifier).state = true;
    ref.invalidate(currentUserProvider);

    // 🔥 Step 5: Get user data
    final userData = result['user'];
    
    if (userData == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_data_missing');
      }
      return;
    }
    
    // 🔥 Step 6: Send FCM token
    await _sendFcmTokenForUser(userData);
    
    // 🔥 Step 7: Show success message
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    }
    
    ref.invalidate(currentUserProvider);
    
    if (!mounted) return;
    
    // 🔥 Step 8: Navigate
    _navigateToHome(userData);
    
  } on DioException catch (e) {
    // 🔥 Handle network/API errors
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    ref.read(authStateProvider.notifier).state = false;
    
  } catch (e) {
    // 🔥 Handle any other error
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
    ref.read(authStateProvider.notifier).state = false;
    
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}

Future<void> _completeDriverRegistration(String firebaseUid) async {
  try {
    final registrationData = widget.registrationData;
    
    if (registrationData == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.registration_data_missing');
      }
      return;
    }
    
    final Map<String, dynamic> requestData = {
      'name': registrationData['name'] ?? '',
      'phone': registrationData['phone'] ?? '',
      'password': registrationData['password'] ?? '',
      'password_confirmation': registrationData['password_confirmation'] ?? '',
      'firebase_uid': firebaseUid,
      'avatar': registrationData['avatar'] ?? '',
    };
    
    // 🔥 Step 1: Register driver
    final result = await ref.read(deliveryDriverRegisterProvider(requestData).future);

    // 🔥 Step 2: Handle ERROR response (NO token error check - this is registration)
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
      
      if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      }
      return;
    }

    // 🔥 Step 3: Clear old data and set NEW token
    await _clearOldUserData();
    
    final token = result['token'];
    if (token != null) {
      await SecureStorage.setToken(token.toString());
      await ApiClient.setAuthHeader();
    }
    
    // 🔥 Step 4: Set auth state
    ref.read(authStateProvider.notifier).state = true;
    ref.invalidate(currentUserProvider);
    
    // 🔥 Step 5: Extract user data
    Map<String, dynamic>? userData;
    
    if (result.containsKey('user')) {
      userData = result['user'] as Map<String, dynamic>?;
    } else {
      // Try to extract user data from response
      userData = {};
      final keys = ['id', 'name', 'number_phone', 'status', 'role_name'];
      for (var key in keys) {
        if (result.containsKey(key)) {
          userData[key] = result[key];
        }
      }
    }
    
    if (userData == null || userData.isEmpty) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_data_missing');
      }
      return;
    }
    
    // 🔥 Step 6: Show success message
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    }
    
    ref.invalidate(currentUserProvider);
    
    if (!mounted) return;
    
    // 🔥 Step 7: Check status and navigate
    final status = userData['status']?.toString().toLowerCase() ?? 'pending';
    
    if (status == 'approved') {
      await _sendFcmTokenForUser(userData);
      _navigateToDeliveryHome();
    } else {
      final userForNotApproved = {
        'id': userData['id'] ?? result['id'] ?? 0,
        'name': userData['name'] ?? registrationData['name'],
        'number_phone': userData['number_phone'] ?? registrationData['phone'],
        'status': status,
        'role_name': userData['role_name'] ?? 'delivery_driver',
      };
      _navigateToNotApprovedPage(userForNotApproved);
    }
    
  } on DioException catch (e) {
    // 🔥 Handle network/API errors
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    ref.read(authStateProvider.notifier).state = false;
    
  } catch (e) {
    // 🔥 Handle any other error
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
    ref.read(authStateProvider.notifier).state = false;
    
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}
 
Future<void> _handleForgotPassword(String firebaseUid) async {
  try {
    final Map<String, dynamic> requestData = {
      'firebase_uid': firebaseUid,
      'purpose': 'forgot_password',
      'phone': widget.phoneNumber,
    };
    
    // 🔥 Step 1: Verify Firebase token
    final result = await ref.read(verifyFirebaseTokenProvider(requestData).future);
    
    // 🔥 Step 2: Handle ERROR response (NO token error check - user resetting password)
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
      
      if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      }
      return;
    }

    // 🔥 Step 3: Extract success message
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    }

    // 🔥 Step 4: Extract user data
    dynamic data = result['data'];
    Map<String, dynamic>? userData;
    
    if (data is Map<String, dynamic>) {
      // Check if data contains nested structure
      if (data.containsKey('success') && data['data'] != null) {
        // Nested structure: data -> data -> user
        final innerData = data['data'];
        if (innerData is Map<String, dynamic>) {
          userData = innerData['user'];
        }
      } else if (data.containsKey('user')) {
        // Direct structure: data -> user
        userData = data['user'];
      } else {
        // Data itself might be the user data
        userData = data;
      }
    }
    
    if (userData == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_data_missing');
      }
      return;
    }
    
    final userId = userData['id']?.toString();
    
    if (userId == null || userId.isEmpty) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_id_missing');
      }
      return;
    }
    
    // 🔥 Step 5: Navigate to reset password
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ResetPasswordPage(userId: int.tryParse(userId) ?? 0),
        ),
      );
    }
    
  } on DioException catch (e) {
    // 🔥 Handle network/API errors
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    
  } catch (e) {
    // 🔥 Handle any other error
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
    
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}

Future<void> _handlePhoneChange(String firebaseUid) async {
  try {
    // 🔥 Step 1: Get actual current phone from user data
    String? actualCurrentPhone = widget.oldPhoneNumber;
    
    try {
      final userResult = await ref.read(currentUserProvider.future);
      if (userResult['success'] == true && userResult['data'] != null) {
        final userData = userResult['data'];
        actualCurrentPhone = userData['number_phone']?.toString();
      }
    } catch (e) {
      // Ignore error, use widget.oldPhoneNumber
    }
    
    if (actualCurrentPhone == null || actualCurrentPhone.isEmpty) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.phone_not_found');
      }
      return;
    }
    
    final Map<String, dynamic> requestData = {
      'firebase_uid': firebaseUid,
      'purpose': 'change_phone',
      'phone': widget.phoneNumber,
      'old_phone': actualCurrentPhone,
      'user_id': widget.userId,
    };
    
    // 🔥 Step 2: Verify Firebase token and change phone
    final result = await ref.read(verifyFirebaseTokenProvider(requestData).future);
    
    // 🔥 Step 3: Handle ERROR response (YES token error check - user is authenticated)
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
      
      // ✅ Check for token errors (user is authenticated during phone change)
      if (errorKey != null && 
          ErrorMapper.getMessageType(errorKey) == 'token_error') {
        if (mounted) {
          MessageHandler.showMessage(context, 'auth.errors.unauthenticated');
        }
      } else if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      }
      return;
    }

    // 🔥 Step 4: Extract data
    final data = result['data'];
    
    if (data == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'validation.error_user_data_missing');
      }
      return;
    }
    
    final userData = data['user'];
    
    // 🔥 Step 5: Update local user data
    await _updateLocalUserData(userData);
    
    // 🔥 Step 6: Show success message
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    } else if (mounted) {
      // Fallback success message
      MessageHandler.showMessage(context, 'validation.success_phone_changed');
    }
    
    await Future.delayed(const Duration(milliseconds: 2));
    
    if (!mounted) return;
    
    // 🔥 Step 7: Navigate based on role
    final role = widget.userRole ?? userData?['role_name']?.toString().toLowerCase();
    if (role != null) {
      _navigateBasedOnRole(role);
    } else {
      Navigator.popUntil(context, (route) => route.isFirst);
    }
    
  } on DioException catch (e) {
    // 🔥 Handle network/API errors
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    
  } catch (e) {
    // 🔥 Handle any other error
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
    
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}
  
  Future<void> _updateLocalUserData(Map<String, dynamic>? userData) async {
    if (userData == null) return;
    
    try {
      final prefs = await SharedPreferences.getInstance();
      
      final currentUserJson = prefs.getString('current_user');
      if (currentUserJson != null) {
        final currentUser = jsonDecode(currentUserJson) as Map<String, dynamic>;
        currentUser['number_phone'] = userData['number_phone'];
        currentUser['firebase_uid'] = userData['firebase_uid'];
        
        await prefs.setString('current_user', jsonEncode(currentUser));
      }
      
      final token = userData['token']?.toString();
      if (token != null && token.isNotEmpty) {
        await SecureStorage.setToken(token);
        await ApiClient.setAuthHeader();
      }
      
    } catch (e) {
    }
  }

  Future<void> _clearOldUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('current_user');
      await prefs.remove('firebase_blocked_until');
      await SecureStorage.deleteToken();
      
      ref.read(authStateProvider.notifier).state = false;
      ref.read(deliveryManStatusProvider.notifier).state = DeliveryManStatus.offline;
      ref.read(currentDeliveryManIdProvider.notifier).state = 0;
      
    } catch (e) {
    }
  }

  Future<void> _sendFcmTokenForUser(Map<String, dynamic>? userData) async {
    try {
      if (userData == null) return;
      
      await FirebaseMessaging.instance.deleteToken();
      final fcmToken = await FirebaseMessaging.instance.getToken();

      if (fcmToken != null) {
        final result = await ref.read(updateFcmTokenProvider(fcmToken).future);
        
        if (result['success'] == true) {
          final role = userData['role_name']?.toString().toLowerCase();
        } else {
        }
      }
    } catch (e) {
    }
  }

  void _navigateToHome(Map<String, dynamic>? userData) {
    if (userData == null) {
      // 🔥 UPDATED: استخدام النظام الجديد
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_data_not_found');
      }
      return;
    }
    
    final role = userData['role_name']?.toString().toLowerCase();
    if (role != null) {
      _navigateBasedOnRole(role);
    } else {
      // 🔥 UPDATED: استخدام النظام الجديد
      if (mounted) {
        MessageHandler.showMessage(context, 'error.user_role_not_found');
      }
    }
  }

  void _navigateBasedOnRole(String? role) {
    if (!mounted) return;
    
    if (role == null) {
      // 🔥 UPDATED: استخدام النظام الجديد
      MessageHandler.showMessage(context, 'error.user_role_not_found');
      return;
    }
    
    switch (role) {
      case 'client':
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const ClientHomePage()),
          (route) => false,
        );
        break;
        
      case 'delivery_driver':
        _navigateToDeliveryHome();
        break;
        
      case 'delivery_admin':
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const AdminHomePage()),
          (route) => false,
        );
        break;
        
      default:
        // 🔥 UPDATED: استخدام النظام الجديد
        MessageHandler.showMessage(context, 'error.unknown_role');
    }
  }

  void _navigateToDeliveryHome() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const DeliveryHomePage()),
      (route) => false,
    );
  }

 void _navigateToNotApprovedPage(Map<String, dynamic> userData) {
  if (!mounted) {
    return;
  }
  
  final status = userData['status']?.toString().toLowerCase() ?? 'pending';

  // Delay navigation slightly to ensure UI is ready
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) {
      return;
    }
    
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => NotApprovedPage(
          status: status,
          user: userData,
          fromVerifyPage: true,
        ),
      ),
      (route) => false,
    );
  });
}

  void _clearOtpField() {
    _otpController.clear();
    _otpFocusNode.requestFocus();
  }




  Future<void> _resendCode() async {
    if (_isFirebaseBlocked) {
      // final hours = _blockTimeRemaining ~/ 3600;
      // final minutes = (_blockTimeRemaining % 3600) ~/ 60;
      // 🔥 UPDATED: استخدام النظام الجديد
      if (mounted) {
        MessageHandler.showMessage(context, 'error.firebase_blocked');
      }
      return;
    }

    if (_countdown > 0) return;
    
    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    try {
      
      // Format phone for Firebase
      String formattedPhone;
      final cleanPhone = widget.phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
      
      if (cleanPhone.startsWith('0') && cleanPhone.length == 10) {
        formattedPhone = '+212${cleanPhone.substring(1)}';
      } else if (cleanPhone.length == 9) {
        formattedPhone = '+212$cleanPhone';
      } else if (cleanPhone.startsWith('212') && cleanPhone.length == 12) {
        formattedPhone = '+$cleanPhone';
      } else {
        formattedPhone = '+212$cleanPhone';
      }
      
      await FirebaseAuthService.resendOTP(formattedPhone);
      
      _startCountdown();
      
      // 🔥 UPDATED: استخدام النظام الجديد
      if (mounted) {
        MessageHandler.showMessage(context, 'success.otp_resent');
      }
      
      _clearOtpField();
      _otpFocusNode.requestFocus();
      
    } on FirebaseAuthException catch (e) {
      
      // 🔥 UPDATED: استخدام FirebaseAuthService.getFirebaseErrorKey مباشرة
      if (mounted) {
        MessageHandler.showMessage(context, FirebaseAuthService.getFirebaseErrorKey(e));
      }
    } catch (e) {
      
      // 🔥 UPDATED: استخدام النظام الجديد
      if (mounted) {
        MessageHandler.showMessage(context, 'error.unknown');
      }
    } finally {
      if (mounted) {
        setState(() => _isResending = false);
      }
    }
  }

  @override
  void dispose() {
    _otpController.dispose();
    _otpFocusNode.dispose();
    _countdownTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String blockMessage = '';
    if (_isFirebaseBlocked) {
      final hours = _blockTimeRemaining ~/ 3600;
      final minutes = (_blockTimeRemaining % 3600) ~/ 60;
      blockMessage = tr('verify.firebase_blocked_message', namedArgs: {
        'hours': hours.toString(),
        'minutes': minutes.toString(),
      });
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Color(0xFFC63232)),
          onPressed: _isLoading ? null : () => Navigator.pop(context),
        ),
        title: Text(
          _getPageTitle(),
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: MediaQuery.of(context).size.height - 
                         MediaQuery.of(context).padding.top - 
                         kToolbarHeight,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 20),
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCFC000).withOpacity(0.1), // primaryYellow
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFCFC000).withOpacity(0.3), // primaryYellow
                      width: 2,
                    ),
                  ),
                  child: Icon(
                    _getPageIcon(),
                    size: 30,
                    color: const Color(0xFFC63232), // secondaryRed
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  _getHeaderText(),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.black87,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _getDescriptionText(),
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF666666), // greyText
                    height: 1.5,
                  ),
                  textAlign: TextAlign.center,
                ),
                
                if (_isFirebaseBlocked)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFC63232).withOpacity(0.1), // secondaryRed
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFC63232)), // secondaryRed
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning, color: Color(0xFFC63232)), // secondaryRed
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              blockMessage,
                              style: const TextStyle(
                                color: Color(0xFFC63232), // secondaryRed
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                
                const SizedBox(height: 30),
                
                TextField(
                  controller: _otpController,
                  focusNode: _otpFocusNode,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  maxLength: 6,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFC63232), // secondaryRed
                    letterSpacing: 8,
                  ),
                  enabled: !_isFirebaseBlocked && !_isLoading,
                  decoration: InputDecoration(
                    counterText: "",
                    hintText: "••••••",
                    hintStyle: TextStyle(
                      fontSize: 24,
                      color: _isFirebaseBlocked ? 
                        const Color(0xFFF0F0F0) : // lightGrey when disabled
                        const Color(0xFF666666), // greyText when enabled
                      letterSpacing: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: _errorMessage != null ? 
                          const Color(0xFFC63232) : // secondaryRed
                          const Color(0xFFF0F0F0), // lightGrey
                        width: 2,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: Color(0xFFCFC000), // primaryYellow
                        width: 2,
                      ),
                    ),
                    filled: true,
                    fillColor: _errorMessage != null ? 
                      const Color(0xFFC63232).withOpacity(0.05) : // secondaryRed with opacity
                      const Color(0xFFF8F8F8), // greyBg
                    contentPadding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: Color(0xFFC63232), // secondaryRed
                        width: 2,
                      ),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(
                        color: Color(0xFFC63232), // secondaryRed
                        width: 2,
                      ),
                    ),
                  ),
                  onChanged: _isFirebaseBlocked ? null : _onOtpChanged,
                  onSubmitted: _isFirebaseBlocked ? null : (_) => _verifyCode(),
                ),
                const SizedBox(height: 12),
                
                if (_errorMessage != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: Color(0xFFC63232), // secondaryRed
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                const SizedBox(height: 24),
                
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isFirebaseBlocked || _isLoading ? 
                        const Color(0xFFF0F0F0) : // lightGrey when disabled
                        const Color(0xFFCFC000), // primaryYellow when enabled
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      elevation: 2,
                      shadowColor: _isFirebaseBlocked || _isLoading ? 
                        Colors.transparent : 
                        const Color(0xFFCFC000).withOpacity(0.3), // primaryYellow
                    ),
                    onPressed: _isFirebaseBlocked || _isLoading ? null : _verifyCode,
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              valueColor: AlwaysStoppedAnimation(Colors.white),
                            ),
                          )
                        : Text(
                            _getButtonText(),
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: _isFirebaseBlocked || _isLoading ? 
                                const Color(0xFF666666) : // greyText when disabled
                                Colors.white, // white when enabled
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                
                Column(
                  children: [
                    if (_isFirebaseBlocked)
                      Text(
                        tr('verify.firebase_blocked_temporarily'),
                        style: const TextStyle(
                          color: Color(0xFFC63232), // secondaryRed
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        ),
                      )
                    else if (_countdown > 0)
                      RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: tr('verify.resend_countdown_prefix'),
                              style: const TextStyle(
                                color: Color(0xFF666666), // greyText
                                fontWeight: FontWeight.w500,
                                fontSize: 12,
                              ),
                            ),
                            TextSpan(
                              text: "$_countdown ",
                              style: const TextStyle(
                                color: Color(0xFFCFC000), // primaryYellow
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            TextSpan(
                              text: tr('verify.resend_countdown_suffix'),
                              style: const TextStyle(
                                color: Color(0xFF666666), // greyText
                                fontWeight: FontWeight.w500,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (_isResending)
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          valueColor: AlwaysStoppedAnimation(Color(0xFFCFC000)), // primaryYellow
                        ),
                      )
                    else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            tr('verify.didnt_receive_code'),
                            style: const TextStyle(
                              color: Color(0xFF666666), // greyText
                              fontWeight: FontWeight.w500,
                              fontSize: 12,
                            ),
                          ),
                          GestureDetector(
                            onTap: _isFirebaseBlocked ? null : _resendCode,
                            child: Text(
                              tr('verify.resend'),
                              style: TextStyle(
                                color: _isFirebaseBlocked ? 
                                  const Color(0xFFF0F0F0) : // lightGrey when disabled
                                  const Color(0xFFCFC000), // primaryYellow when enabled
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                
                // Help text for reCAPTCHA errors
                if (!_isFirebaseBlocked && _countdown == 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      tr('verify.recaptcha_help'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF666666), // greyText
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _getPageTitle() {
    switch (widget.flowType) {
      case 'forgot_password':
        return tr('verify.page_title.forgot_password');
      case 'change_phone':
        return tr('verify.page_title.change_phone');
      default:
        return tr('verify.page_title.default');
    }
  }

  IconData _getPageIcon() {
    switch (widget.flowType) {
      case 'forgot_password':
        return Icons.lock_reset;
      case 'change_phone':
        return Icons.phone_android;
      default:
        return Icons.verified_user;
    }
  }

  String _getHeaderText() {
    switch (widget.flowType) {
      case 'forgot_password':
        return tr('verify.header.forgot_password');
      case 'change_phone':
        return tr('verify.header.change_phone');
      default:
        return tr('verify.header.default');
    }
  }

  String _getDescriptionText() {
    switch (widget.flowType) {
      case 'forgot_password':
        return tr('verify.description.forgot_password', namedArgs: {'phone': widget.phoneNumber});
      case 'change_phone':
        return tr('verify.description.change_phone', namedArgs: {'phone': widget.phoneNumber});
      default:
        return tr('verify.description.default', namedArgs: {'phone': widget.phoneNumber});
    }
  }

  String _getButtonText() {
    switch (widget.flowType) {
      case 'forgot_password':
        return tr('verify.button.forgot_password');
      case 'change_phone':
        return tr('verify.button.change_phone');
      default:
        return tr('verify.button.default');
    }
  }
}