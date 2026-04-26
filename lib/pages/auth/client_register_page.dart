// lib/pages/auth/register_page.dart
// ignore_for_file: empty_catches

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/pages/auth/verify_page.dart';
import 'package:easy_localization/easy_localization.dart';

// Color Palette
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // ✅ FIXED: Proper input sanitization - SEPARATE functions for different fields
  String _sanitizeName(String input) {
    // For names: remove dangerous HTML/JS characters
    return input
        .replaceAll('<', '')
        .replaceAll('>', '')
        .replaceAll('&', '')
        .replaceAll('"', '')
        .replaceAll("'", '')
        .replaceAll(';', '')
        .replaceAll('javascript:', '')
        .replaceAll('onerror', '')
        .replaceAll('onload', '')
        .trim();
  }

  // ✅ FIXED: Phone sanitization - only remove non-digits
  String _sanitizePhone(String input) {
    return input.replaceAll(RegExp(r'[^0-9]'), '');
  }

  // ✅ FIXED: Password validation WITHOUT modifying the password
  String? _validatePassword(String? password) {
    if (password == null || password.isEmpty) {
      return 'register_page.password_required'.tr();
    }

    if (password.length < 8) {
      return 'register_page.password_min_length'.tr();
    }

    // ✅ Block obvious malicious patterns (without modifying password)
    final maliciousPatterns = [
      RegExp(r'<script\b[^>]*>', caseSensitive: false),
      RegExp(r'javascript:', caseSensitive: false),
      RegExp(r'data:', caseSensitive: false),
      RegExp(
        r'''<img\s+[^>]*src\s*=\s*["']javascript:''',
        caseSensitive: false,
      ), // img with javascript
      RegExp(
        r'''on\w+\s*=\s*["'][^"']*["']''',
        caseSensitive: false,
      ), // HTML event handlers
    ];

    for (final pattern in maliciousPatterns) {
      if (pattern.hasMatch(password)) {
        return 'common.password_invalid_pattern'.tr();
      }
    }

    // ✅ Smart SQL pattern detection
    final sqlPatterns = [
      RegExp(r'\bSELECT\s+\*', caseSensitive: false),
      RegExp(r'\bINSERT\s+INTO', caseSensitive: false),
      RegExp(r'\bUPDATE\s+\w+\s+SET', caseSensitive: false),
      RegExp(r'\bDELETE\s+FROM', caseSensitive: false),
      RegExp(r'\bDROP\s+TABLE', caseSensitive: false),
      RegExp(r'\bUNION\s+SELECT', caseSensitive: false),
      RegExp(r'OR\s+1\s*=\s*1', caseSensitive: false),
      RegExp(r'--\s*$'),
      RegExp(r';.*--'),
      RegExp(r';.*SELECT', caseSensitive: false),
    ];

    for (final pattern in sqlPatterns) {
      if (pattern.hasMatch(password)) {
        return 'common.password_invalid_sql_pattern'.tr();
      }
    }

    return null;
  }

  Future<void> _clearOldUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('current_user');
      await prefs.remove('firebase_blocked_until');
      await SecureStorage.deleteToken();
      await FirebaseAuthService.signOut();
      ref.read(authStateProvider.notifier).state = false;
      ref.invalidate(currentUserProvider);
    } catch (e) {}
  }

  Future<void> _register() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final name = _sanitizeName(_nameController.text);
    final phone = _sanitizePhone(_phoneController.text);
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    try {
      await _clearOldUserData();

      // Check if phone number already exists
      try {
        final checkResult = await ref.refresh(checkPhoneProvider(phone).future);

        if (checkResult['exists'] == true) {
          if (mounted) {
            MessageHandler.showMessage(context, 'validation.phone_exists');
          }
          return;
        }
      } catch (e) {}

      // ✅ EMERGENCY FIX: Skip OTP for clients only
      // Create temporary Firebase UID
      final tempFirebaseUid =
          'temp_${phone}_${DateTime.now().millisecondsSinceEpoch}';

      // Call the same registration logic that was in verify page
      await _completeClientRegistration(
        tempFirebaseUid,
        name,
        phone,
        password,
        confirmPassword,
      );
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        MessageHandler.showMessage(
          context,
          FirebaseAuthService.getFirebaseErrorKey(e).tr(),
        );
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

  // ✅ Copy EXACT logic from verify page _completeClientRegistration
  Future<void> _completeClientRegistration(
    String firebaseUid,
    String name,
    String phone,
    String password,
    String confirmPassword,
  ) async {
    try {
      final Map<String, dynamic> requestData = {
        'name': name,
        'phone': phone,
        'password': password,
        'password_confirmation': confirmPassword,
        'firebase_uid': firebaseUid,
      };

      // 🔥 Step 1: Register client
      final result = await ref.read(registerClientProvider(requestData).future);

      // 🔥 Step 2: Handle ERROR response (NO token error check)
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

      // 🔥 Step 7: Navigate directly without success popup

      ref.invalidate(currentUserProvider);

      if (!mounted) return;

      // 🔥 Step 8: Navigate to ClientHomePage ONLY
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const ClientHomePage()),
        (route) => false,
      );
    } on DioException catch (e) {
      if (mounted) {
        final errorKey = ErrorMapper.handleDioError(e);
        MessageHandler.showMessage(context, errorKey);
      }
      ref.read(authStateProvider.notifier).state = false;
    } catch (e) {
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

  // ✅ Copy from verify page
  Future<void> _sendFcmTokenForUser(Map<String, dynamic>? userData) async {
    try {
      if (userData == null) return;

      await FirebaseMessaging.instance.deleteToken();
      final fcmToken = await FirebaseMessaging.instance.getToken();

      if (fcmToken != null) {
        final result = await ref.read(updateFcmTokenProvider(fcmToken).future);

        if (result['success'] == true) {
          final role = userData['role_name']?.toString().toLowerCase();
        } else {}
      }
    } catch (e) {}
  }

  InputDecoration _inputDecoration(
    String label,
    IconData icon, {
    bool isPassword = false,
    VoidCallback? onToggleVisibility,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: greyText),
      filled: true,
      fillColor: greyBg,
      prefixIcon: Icon(icon, color: greyText),
      suffixIcon: isPassword
          ? IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility : Icons.visibility_off,
                color: greyText,
              ),
              onPressed: onToggleVisibility,
            )
          : null,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: lightGrey, width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: primaryYellow, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: secondaryRed, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: secondaryRed, width: 1.5),
      ),
    );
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
          'register_page.title'.tr(),
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 20),
                  Text(
                    'register_page.welcome_title'.tr(),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'register_page.welcome_subtitle'.tr(),
                    style: const TextStyle(fontSize: 16, color: greyText),
                  ),

                  const SizedBox(height: 20),

                  // Full Name
                  TextFormField(
                    controller: _nameController,
                    decoration: _inputDecoration(
                      'register_page.full_name_label'.tr(),
                      Icons.person,
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return 'register_page.full_name_required'.tr();
                      }

                      // ✅ Check for dangerous patterns in name
                      final sanitized = _sanitizeName(val);
                      if (sanitized.isEmpty) {
                        return 'register_page.name_invalid_characters'.tr();
                      }

                      return null;
                    },
                  ),
                  const SizedBox(height: 20),

                  // Phone Number
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: _inputDecoration(
                      'register_page.phone_label'.tr(),
                      Icons.phone,
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return 'register_page.phone_required'.tr();
                      }

                      final cleanPhone = _sanitizePhone(val);

                      if (cleanPhone.length != 10) {
                        return 'register_page.phone_length_error'.tr();
                      }

                      if (!cleanPhone.startsWith('06') &&
                          !cleanPhone.startsWith('07')) {
                        return 'register_page.phone_format_error'.tr();
                      }

                      return null;
                    },
                  ),
                  const SizedBox(height: 20),

                  // Password
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    decoration: _inputDecoration(
                      'register_page.password_label'.tr(),
                      Icons.lock,
                      isPassword: true,
                      onToggleVisibility: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    validator: _validatePassword, // ✅ Use the proper validator
                  ),

                  const SizedBox(height: 20),

                  // Confirm Password
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: _obscureConfirmPassword,
                    decoration: _inputDecoration(
                      'register_page.confirm_password_label'.tr(),
                      Icons.lock_outline,
                      isPassword: true,
                      onToggleVisibility: () => setState(
                        () =>
                            _obscureConfirmPassword = !_obscureConfirmPassword,
                      ),
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return 'register_page.confirm_password_required'.tr();
                      }
                      if (val != _passwordController.text) {
                        return 'register_page.passwords_not_match'.tr();
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 40),

                  // Submit Button
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: secondaryRed,
                        foregroundColor: white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 2,
                        shadowColor: primaryYellow.withOpacity(0.3),
                      ),
                      onPressed: _isLoading ? null : _register,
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
                              'register_page.create_account_button'.tr(),
                              style: const TextStyle(
                                fontSize: 18,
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
    );
  }
}
