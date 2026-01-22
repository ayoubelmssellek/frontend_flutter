// ignore_for_file: empty_catches

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' hide MessageHandler;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/pages/auth/verify_page.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/services/error_handler_service.dart';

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

    // ✅ SECURITY FIX: Clean phone number (remove all non-digits)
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
    
    // ✅ SECURITY FIX: Clean current phone too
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

      // Extract SUCCESS message from check phone (if backend sends one)
      final checkMessageKey = ErrorMapper.extractMessageKey(checkResult);
      if (checkMessageKey != null && mounted) {
        MessageHandler.showMessage(context, checkMessageKey);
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

      // Step 3: Send OTP via Firebase
      String formattedPhoneForFirebase;
      if (cleanPhone.startsWith('0') && cleanPhone.length == 10) {
        formattedPhoneForFirebase = '+212${cleanPhone.substring(1)}';
      } else if (cleanPhone.length == 9) {
        formattedPhoneForFirebase = '+212$cleanPhone';
      } else if (cleanPhone.startsWith('212') && cleanPhone.length == 12) {
        formattedPhoneForFirebase = '+$cleanPhone';
      } else {
        formattedPhoneForFirebase = '+212$cleanPhone';
      }
      
      FirebaseAuthService.clearData();
      await FirebaseAuthService.sendOTP(phoneNumber: formattedPhoneForFirebase);
      
      // Show success message
      if (mounted) {
        MessageHandler.showMessage(context, 'success.otp_sent');
        await Future.delayed(const Duration(milliseconds: 500));
      }
      
      // Navigate
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => VerifyPage(
              flowType: 'change_phone',
              phoneNumber: cleanPhone,
              oldPhoneNumber: cleanCurrentPhone,
              userId: widget.userId,
              userRole: widget.userRole,
            ),
          ),
        );
      }
      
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
              
              const SizedBox(height: 8),
              
              Text(
                'change_phone_page.description'.tr(),
                style: TextStyle(
                  fontSize: 14,
                  color: greyText,
                  height: 1.5,
                ),
              ),
        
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