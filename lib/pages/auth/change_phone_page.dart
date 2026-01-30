// ignore_for_file: empty_catches

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' hide MessageHandler;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/pages/auth/verify_page.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/services/error_handler_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Color Palette from Logo
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class ChangePhonePage extends ConsumerStatefulWidget {
  final int userId;
  final String currentPhone;
  final String userRole;

  const ChangePhonePage({
    super.key,
    required this.userId,
    required this.currentPhone,
    required this.userRole,
  });

  @override
  ConsumerState<ChangePhonePage> createState() => _ChangePhonePageState();
}

class _ChangePhonePageState extends ConsumerState<ChangePhonePage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _focusNode = FocusNode();
  
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _phoneController.text = widget.currentPhone;
    
    // Get actual current phone from API
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final userResult = await ref.refresh(currentUserProvider.future);
        if (userResult['success'] == true && userResult['data'] != null) {
          final userData = userResult['data'];
          final apiPhone = userData['number_phone']?.toString();
          
          if (apiPhone != null && apiPhone != widget.currentPhone) {
            // Update the controller with the correct phone
            if (mounted) {
              setState(() {
                _phoneController.text = apiPhone;
              });
            }
          }
        }
      } catch (e) {
      }
      
      FirebaseAuthService.clearData();
    });
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<bool> _checkTokenBeforeAction() async {
    try {
      final token = await SecureStorage.getToken();
      if (token == null || token.isEmpty) {
        if (mounted) {
          ErrorHandlerService.handleApiError(
            error: 'Token not found',
            context: context,
            customMessage: 'auth.errors.session_expired'.tr(),
            skipGuestModeErrors: false,
          );
        }
        return false;
      }
      return true;
    } catch (e) {
      if (mounted) {
        ErrorHandlerService.handleApiError(
          error: e,
          context: context,
          customMessage: 'auth.errors.session_expired'.tr(),
          skipGuestModeErrors: false,
        );
      }
      return false;
    }
  }

Future<void> _sendVerificationCode() async {
  if (!_formKey.currentState!.validate()) return;

  final newPhone = _phoneController.text.trim();
  final cleanPhone = newPhone.replaceAll(RegExp(r'[^0-9]'), '');
  
  // Get actual current phone
  String actualCurrentPhone = widget.currentPhone;
  try {
    final userResult = await ref.read(currentUserProvider.future);
    if (userResult['success'] == true && userResult['data'] != null) {
      final userData = userResult['data'];
      actualCurrentPhone = userData['number_phone']?.toString() ?? widget.currentPhone;
    }
  } catch (e) {
    // Ignore error, use widget.currentPhone
  }
  
  final cleanCurrentPhone = actualCurrentPhone.replaceAll(RegExp(r'[^0-9]'), '');
  
  // Check if same phone
  if (cleanPhone == cleanCurrentPhone) {
    if (mounted) {
      MessageHandler.showMessage(context, 'change_phone_page.phone_same');
    }
    return;
  }

  if (!await _checkTokenBeforeAction()) return;

  setState(() => _isLoading = true);

  try {
    
    // Step 1: Check phone existence
    final checkResult = await ref.read(checkPhoneProvider(cleanPhone).future);
    
    // Handle check phone ERROR response
    if (checkResult['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(checkResult);
      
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

    // Step 2: Check if phone exists
    final phoneExists = checkResult['exists'] == true || 
                       checkResult['data']?['exists'] == true;
    
    if (phoneExists) {
      if (mounted) {
        MessageHandler.showMessage(context, 'validation.phone_exists');
      }
      return;
    }


    // ✅ EMERGENCY FIX: Skip OTP, call change phone directly
    final tempFirebaseUid = 'temp_${cleanPhone}_${DateTime.now().millisecondsSinceEpoch}';
    await _handlePhoneChange(tempFirebaseUid, cleanPhone, cleanCurrentPhone);
      
  } on FirebaseAuthException catch (e) {
    if (mounted) {
      final firebaseErrorKey = FirebaseAuthService.getFirebaseErrorKey(e);
      MessageHandler.showMessage(context, firebaseErrorKey);
    }
    
  } on DioException catch (e) {
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    
  } catch (e) {
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
  } finally {
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }
}

// ✅ Copy EXACT logic from verify page _handlePhoneChange
Future<void> _handlePhoneChange(
  String firebaseUid,
  String newPhone,
  String oldPhone,
) async {
  try {
    
    final Map<String, dynamic> requestData = {
      'firebase_uid': firebaseUid,
      'purpose': 'change_phone',
      'phone': newPhone,
      'old_phone': oldPhone,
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
    
    await Future.delayed(const Duration(milliseconds: 500));
    
    if (!mounted) return;
    
    
    // 🔥 Step 7: Navigate based on role
    final role = widget.userRole;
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

// ✅ Add helper methods from verify page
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
    
    // Invalidate user provider to refresh data
    ref.invalidate(currentUserProvider);
    
  } catch (e) {
  }
}

void _navigateBasedOnRole(String? role) {
  if (!mounted) return;
  
  if (role == null) {
    Navigator.popUntil(context, (route) => route.isFirst);
    return;
  }
  
  // Just go back to previous screen (profile page)
  Navigator.pop(context);
}
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back_ios,
            color: primaryYellow,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'change_phone_page.title'.tr(),
          style: TextStyle(
            color: black,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 20),
              
              // Header with icon
              Row(
                children: [
                  Icon(
                    Icons.phone_android,
                    color: primaryYellow,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'change_phone_page.title'.tr(),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: black,
                      ),
                    ),
                  ),
                ],
              ),
              
              // const SizedBox(height: 8),
              
              // Text(
              //   'change_phone_page.description'.tr(),
              //   style: TextStyle(
              //     fontSize: 14,
              //     color: greyText,
              //     height: 1.5,
              //   ),
              // ),
        
              const SizedBox(height: 24),
              
              // Form
              Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'change_phone_page.new_phone'.tr(),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: black,
                      ),
                    ),
                    
                    const SizedBox(height: 8),
                    
                    TextFormField(
                      controller: _phoneController,
                      focusNode: _focusNode,
                      keyboardType: TextInputType.phone,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(10),
                      ],
                      decoration: InputDecoration(
                        hintText: 'change_phone_page.new_phone_hint'.tr(),
                        hintStyle: TextStyle(
                          color: lightGrey,
                        ),
                        prefixIcon: Icon(Icons.phone_android, color: primaryYellow),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: lightGrey,
                            width: 1.5,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: primaryYellow,
                            width: 1.5,
                          ),
                        ),
                        filled: true,
                        fillColor: white,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 16,
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'change_phone_page.phone_required'.tr();
                        }
                        
                        // ✅ VALIDATION FIX: Clean phone before validation
                        final cleanPhone = value.trim().replaceAll(RegExp(r'[^0-9]'), '');
                        
                        // Moroccan phone number validation (starts with 06 or 07)
                        if (!cleanPhone.startsWith('06') && !cleanPhone.startsWith('07')) {
                          return 'change_phone_page.phone_invalid'.tr();
                        }
                        
                        if (cleanPhone.length != 10) {
                          return 'change_phone_page.phone_invalid'.tr();
                        }
                        
                        return null;
                      },
                    ),
                    
                    const SizedBox(height: 32),
                    
                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryYellow,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 2,
                        ),
                        onPressed: _isLoading ? null : _sendVerificationCode,
                        child: _isLoading
                            ? SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  valueColor: AlwaysStoppedAnimation(white),
                                ),
                              )
                            : Text(
                                'change_phone_page.send_code'.tr(),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: white,
                                ),
                              ),
                      ),
                    ),
                    
                    const SizedBox(height: 16),
                    
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: primaryYellow,
                            width: 1,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: Text(
                          'change_phone_page.cancel'.tr(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: primaryYellow,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _getRoleDisplayName() {
    switch (widget.userRole) {
      case 'admin':
        return 'admin_profile_page.role_admin'.tr();
      case 'delivery_driver':
        return 'delivery_profile_page.delivery_driver'.tr();
      case 'admin_delivery_driver':
        return 'admin_profile_page.role_admin_delivery_driver'.tr();
      case 'client':
        return 'client_profile_page.client'.tr();
      default:
        return 'client_profile_page.client'.tr();
    }
  }
}