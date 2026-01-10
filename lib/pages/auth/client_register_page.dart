// lib/pages/auth/register_page.dart
// ignore_for_file: empty_catches

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/core/message_handler.dart';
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

  // Clear old user data
  Future<void> _clearOldUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('current_user');
      await prefs.remove('firebase_blocked_until');
      await SecureStorage.deleteToken();
      await FirebaseAuthService.signOut();
      ref.read(authStateProvider.notifier).state = false;
      ref.invalidate(currentUserProvider);
    } catch (e) {
      // Silently ignore
    }
  }

  // Main registration function
  Future<void> _register() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final password = _passwordController.text.trim();
    final confirmPassword = _confirmPasswordController.text.trim();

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
      } catch (e) {
        // Silently ignore
      }

      // Format phone
      String formattedPhone;
      final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
      
      if (cleanPhone.startsWith('0') && cleanPhone.length == 10) {
        formattedPhone = '+212${cleanPhone.substring(1)}';
      } else if (cleanPhone.length == 9) {
        formattedPhone = '+212$cleanPhone';
      } else if (cleanPhone.startsWith('212') && cleanPhone.length == 12) {
        formattedPhone = '+$cleanPhone';
      } else {
        formattedPhone = '+212$cleanPhone';
      }

      // Send OTP
      await FirebaseAuthService.sendOTP(phoneNumber: formattedPhone);

      // Navigate
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => VerifyPage(
              flowType: 'client_register',
              phoneNumber: phone,
              registrationData: {
                'name': name,
                'phone': phone,
                'password': password,
                'password_confirmation': confirmPassword,
              },
            ),
          ),
        );
      }
      
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        MessageHandler.showMessage(context, FirebaseAuthService.getFirebaseErrorKey(e).tr());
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

  InputDecoration _inputDecoration(String label, IconData icon, {bool isPassword = false, VoidCallback? onToggleVisibility}) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: greyText),
      filled: true,
      fillColor: greyBg,
      prefixIcon: Icon(icon, color: greyText),
      suffixIcon: isPassword ? IconButton(
        icon: Icon(
          _obscurePassword ? Icons.visibility : Icons.visibility_off,
          color: greyText,
        ),
        onPressed: onToggleVisibility,
      ) : null,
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
                    style: const TextStyle(
                      fontSize: 16,
                      color: greyText,
                    ),
                  ),
                  
                  const SizedBox(height: 20),

                  // Full Name
                  TextFormField(
                    controller: _nameController,
                    decoration: _inputDecoration(
                      'register_page.full_name_label'.tr(),
                      Icons.person
                    ),
                    validator: (val) => val == null || val.isEmpty 
                      ? 'register_page.full_name_required'.tr() 
                      : null,
                  ),
                  const SizedBox(height: 20),

                  // Phone Number
                  TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: _inputDecoration(
                      'register_page.phone_label'.tr(),
                      Icons.phone
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return 'register_page.phone_required'.tr();
                      }
                      
                      final phone = val.trim();
                      final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
                      
                      if (cleanPhone.length != 10) {
                        return 'register_page.phone_length_error'.tr();
                      }
                      
                      if (!cleanPhone.startsWith('06') && !cleanPhone.startsWith('07')) {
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
                      onToggleVisibility: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    validator: (val) {
                      if (val == null || val.isEmpty) {
                        return 'register_page.password_required'.tr();
                      }
                      if (val.length < 8) {
                        return 'register_page.password_min_length'.tr();
                      }
                      
                      return null;
                    },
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
                      onToggleVisibility: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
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