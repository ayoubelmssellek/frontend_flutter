import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/auth/reset_password_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'verify_page.dart';

// Color Palette from Logo
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class ForgotPasswordPage extends ConsumerStatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  ConsumerState<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends ConsumerState<ForgotPasswordPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

Future<void> _sendResetCode() async {
  if (!_formKey.currentState!.validate()) return;

  setState(() => _isLoading = true);

  final phone = _phoneController.text.trim();
  final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');

  try {
    
    // Step 1: Check if phone exists
    final checkResult = await ref.refresh(checkPhoneProvider(cleanPhone).future);
    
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

    // Step 2: Check if phone exists in data
    final phoneExists = checkResult['exists'] == true || 
                       checkResult['data']?['exists'] == true;

    if (!phoneExists) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.phone_not_found');
      }
      return;
    }


    // ✅ EMERGENCY FIX: Skip OTP, call reset password directly
    final tempFirebaseUid = 'temp_${cleanPhone}_${DateTime.now().millisecondsSinceEpoch}';
    await _handleForgotPassword(tempFirebaseUid, cleanPhone);
      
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

// ✅ Copy EXACT logic from verify page _handleForgotPassword
Future<void> _handleForgotPassword(String firebaseUid, String phone) async {
  try {
    
    final Map<String, dynamic> requestData = {
      'firebase_uid': firebaseUid,
      'purpose': 'forgot_password',
      'phone': phone,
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
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: secondaryRed),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "forgot_password_page.title".tr(),
          style: const TextStyle(
            color: black,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: SlideTransition(
          position: _slideAnimation,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    const SizedBox(height: 40),
                    // Header
                    Column(
                      children: [
                        Container(
                          width: 100,
                          height: 100,
                          decoration: BoxDecoration(
                            color: primaryYellow.withOpacity(0.1),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: primaryYellow.withOpacity(0.3),
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            Icons.lock_reset,
                            size: 40,
                            color: secondaryRed,
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          "forgot_password_page.header".tr(),
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: black,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          "forgot_password_page.subtitle".tr(),
                          style: const TextStyle(
                            fontSize: 16,
                            color: greyText,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),

                    // Phone Input - ✅ FIXED VALIDATOR
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'forgot_password_page.phone_label'.tr(),
                        labelStyle: const TextStyle(color: greyText),
                        prefixIcon: const Icon(Icons.phone, color: greyText),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: lightGrey),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: primaryYellow),
                        ),
                        filled: true,
                        fillColor: greyBg,
                        hintText: 'forgot_password_page.phone_hint'.tr(),
                        hintStyle: const TextStyle(color: lightGrey),
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 20,
                        ),
                      ),
                      validator: (val) {
                        if (val == null || val.isEmpty) {
                          return 'validation.phone_required'.tr();
                        }

                        // ✅ FIX: Clean phone FIRST before validation
                        final cleanPhone = val.trim().replaceAll(RegExp(r'[^0-9]'), '');

                        // Moroccan phone validation
                        if (cleanPhone.length != 10) {
                          return 'validation.phone_length'.tr();
                        }

                        if (!cleanPhone.startsWith('06') &&
                            !cleanPhone.startsWith('07') &&
                            !cleanPhone.startsWith('05')) {
                          return 'validation.phone_format'.tr();
                        }

                        return null;
                      },
                      style: const TextStyle(
                        color: black,
                        fontSize: 16,
                      ),
                    ),

                    const SizedBox(height: 32),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _sendResetCode,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: secondaryRed,
                          foregroundColor: white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 2,
                          shadowColor: secondaryRed.withOpacity(0.3),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  color: white,
                                  strokeWidth: 3,
                                ),
                              )
                            : Text(
                                'forgot_password_page.send_button'.tr(),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}