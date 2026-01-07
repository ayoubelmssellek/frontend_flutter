import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/pages/auth/forgot_password_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/services/error_handler_service.dart';
import 'package:food_app/core/secure_storage.dart';

// Color Palette from Logo
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});

  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _currentPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  
  bool _isLoading = false;
  bool _obscureCurrentPassword = true;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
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

Future<void> _changePassword() async {
  if (!_formKey.currentState!.validate()) return;
  if (!await _checkTokenBeforeAction()) return;

  setState(() => _isLoading = true);

  try {
    final passwordData = {
      'current_password': _currentPasswordController.text,
      'new_password': _newPasswordController.text,
      'confirm_password': _confirmPasswordController.text,
    };
     
    final result = await ref.read(changePasswordProvider(passwordData).future);
    
    // 🔥 الخطوة 1: إذا فشل تغيير كلمة المرور
    if (result['success'] != true) {
      final errorKey = ErrorMapper.extractMessageKey(result);
   
      
      // 🔥 استثناء: إذا كان token error أثناء تغيير كلمة المرور
      if (errorKey != null && 
          ErrorMapper.getMessageType(errorKey) == 'token_error') {
        if (mounted) {
          MessageHandler.showMessage(context, 'auth.errors.unauthenticated');
        }
      } 
      // 🔥 عرض الخطأ العادي
      else if (errorKey != null && mounted) {
        MessageHandler.showMessage(context, errorKey);
      } 
      // 🔧 للتوافق المؤقت فقط (النظام القديم)
      else if (mounted) {
        MessageHandler.showMessage(context, 'profile.error.password_change_failed');
      }
      return;
    }

    // 🔥 الخطوة 2: إذا نجح تغيير كلمة المرور - عرض رسالة النجاح
    final messageKey = ErrorMapper.extractMessageKey(result);
    if (messageKey != null && mounted) {
      MessageHandler.showMessage(context, messageKey);
    } else if (mounted) {
      // استخدام مفتاح النجاح الافتراضي
      MessageHandler.showMessage(context, 'profile.success.password_changed');
    }

    // الانتظار قليلاً ثم إغلاق الصفحة
    if (mounted) {
      await Future.delayed(const Duration(milliseconds: 500));
      Navigator.pop(context);
    }

  } on DioException catch (e) {
    // 🔥 معالجة أخطاء الشبكة
    if (mounted) {
      final errorKey = ErrorMapper.handleDioError(e);
      MessageHandler.showMessage(context, errorKey);
    }
    
  } catch (e) {
    // 🔥 معالجة أي خطأ آخر
    if (mounted) {
      MessageHandler.showMessage(context, 'error.unknown');
    }
  } finally {
    if (mounted) setState(() => _isLoading = false);
  }
}
 
 
  void _navigateToForgotPassword() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ForgotPasswordPage()),
    );
  }

  String? _validateConfirmPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'delivery_profile_page.confirm_password_required'.tr();
    }
    if (value != _newPasswordController.text) {
      return 'delivery_profile_page.passwords_not_match'.tr();
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Color(0xFFC63232)), // secondaryRed
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'delivery_profile_page.change_password'.tr(),
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'delivery_profile_page.change_password'.tr(),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'delivery_profile_page.change_password_description'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        color: greyText,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 40),

                // Current Password Field
                TextFormField(
                  controller: _currentPasswordController,
                  decoration: InputDecoration(
                    labelText: 'delivery_profile_page.current_password'.tr(),
                    labelStyle: const TextStyle(color: greyText),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: lightGrey),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: primaryYellow),
                    ),
                    prefixIcon: const Icon(Icons.lock, color: greyText),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureCurrentPassword ? Icons.visibility : Icons.visibility_off,
                        color: greyText,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscureCurrentPassword = !_obscureCurrentPassword;
                        });
                      },
                    ),
                    filled: true,
                    fillColor: greyBg,
                  ),
                  obscureText: _obscureCurrentPassword,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'delivery_profile_page.current_password_required'.tr();
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 20),

                // New Password Field
                TextFormField(
                  controller: _newPasswordController,
                  decoration: InputDecoration(
                    labelText: 'delivery_profile_page.new_password'.tr(),
                    labelStyle: const TextStyle(color: greyText),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: lightGrey),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: primaryYellow),
                    ),
                    prefixIcon: const Icon(Icons.lock_outline, color: greyText),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureNewPassword ? Icons.visibility : Icons.visibility_off,
                        color: greyText,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscureNewPassword = !_obscureNewPassword;
                        });
                      },
                    ),
                    filled: true,
                    fillColor: greyBg,
                  ),
                  obscureText: _obscureNewPassword,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'delivery_profile_page.new_password_required'.tr();
                    }
                    if (value.length < 8) {
                      return 'delivery_profile_page.password_min_length'.tr();
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    'delivery_profile_page.password_hint'.tr(),
                    style: const TextStyle(
                      fontSize: 12,
                      color: greyText,
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Confirm Password Field
                TextFormField(
                  controller: _confirmPasswordController,
                  decoration: InputDecoration(
                    labelText: 'delivery_profile_page.confirm_password'.tr(),
                    labelStyle: const TextStyle(color: greyText),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: lightGrey),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: primaryYellow),
                    ),
                    prefixIcon: const Icon(Icons.lock_outline, color: greyText),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureConfirmPassword ? Icons.visibility : Icons.visibility_off,
                        color: greyText,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscureConfirmPassword = !_obscureConfirmPassword;
                        });
                      },
                    ),
                    filled: true,
                    fillColor: greyBg,
                  ),
                  obscureText: _obscureConfirmPassword,
                  validator: _validateConfirmPassword,
                ),
                const SizedBox(height: 32),

                // Change Password Button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _changePassword,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryYellow,
                      foregroundColor: white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 2,
                      shadowColor: primaryYellow.withOpacity(0.3),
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
                            'delivery_profile_page.change_password_button'.tr(),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 20),

                // Forgot Password Link
                Center(
                  child: TextButton(
                    onPressed: _navigateToForgotPassword,
                    child: Text(
                      'delivery_profile_page.forgot_password'.tr(),
                      style: const TextStyle(
                        color: secondaryRed,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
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
}