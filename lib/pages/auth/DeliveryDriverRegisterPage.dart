// ignore_for_file: empty_catches

import 'dart:io';
import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:flutter/foundation.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/pages/delivery/not_approved_page.dart';
import 'package:image_picker/image_picker.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'verify_page.dart';

class DeliveryDriverRegisterPage extends ConsumerStatefulWidget {
  const DeliveryDriverRegisterPage({super.key});

  @override
  ConsumerState<DeliveryDriverRegisterPage> createState() =>
      _DeliveryDriverRegisterPageState();
}

class _DeliveryDriverRegisterPageState
    extends ConsumerState<DeliveryDriverRegisterPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _whatsappController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;
  String? _imageError;
  File? _avatarImage;

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(
          CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
        );

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    _nameController.dispose();
    _whatsappController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // ✅ FIXED: Separate sanitization functions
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
      return 'auth_page.password_required'.tr();
    }

    if (password.length < 8) {
      return 'auth_page.password_too_short'.tr();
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

      ref.read(authStateProvider.notifier).state = false;

      ref.invalidate(currentUserProvider);
    } catch (e) {}
  }

  Future<void> _pickImage() async {
    showModalBottomSheet(
      context: context,
      builder: (BuildContext context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.photo_library,
                  color: Color(0xFF666666),
                ),
                title: Text(
                  'auth_page.pick_from_gallery'.tr(),
                  style: TextStyle(color: Colors.grey.shade800),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _pickImageFromGallery();
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Color(0xFF666666)),
                title: Text(
                  'auth_page.take_photo'.tr(),
                  style: TextStyle(color: Colors.grey.shade800),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _pickImageFromCamera();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickImageFromGallery() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
    );
    if (image != null) {
      setState(() {
        _avatarImage = File(image.path);
        _imageError = null;
      });
    }
  }

  Future<void> _pickImageFromCamera() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
    );
    if (image != null) {
      setState(() {
        _avatarImage = File(image.path);
        _imageError = null;
      });
    }
  }

  Future<void> _register() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    // Validate image is selected (REQUIRED)
    if (_avatarImage == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'validation.image_required');
      }
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final name = _sanitizeName(_nameController.text);
    final phone = _sanitizePhone(_whatsappController.text);
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;
    final avatar = _avatarImage;

    try {
      // STEP 1: Clear old user data before register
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
        // Continue with registration even if check fails
      }

      if (!mounted) return;
      // Leave register immediately — OTP is sent only on VerifyPage.
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).clearSnackBars();
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => VerifyPage(
            flowType: 'driver_register',
            phoneNumber: phone,
            registrationData: {
              'name': name,
              'phone': phone,
              'password': password,
              'password_confirmation': confirmPassword,
              'avatar': avatar,
            },
          ),
        ),
      );
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
      return;
    } catch (e) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.unknown');
      }
    } finally {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    }
  }

  // ✅ Copy EXACT logic from verify page _completeDriverRegistration
  Future<void> _completeDriverRegistration(
    String firebaseUid,
    String name,
    String phone,
    String password,
    String confirmPassword,
    dynamic avatar,
  ) async {
    try {
      final Map<String, dynamic> requestData = {
        'name': name,
        'phone': phone,
        'password': password,
        'password_confirmation': confirmPassword,
        'firebase_uid': firebaseUid,
        'avatar': avatar ?? '',
      };

      // 🔥 Step 1: Register driver
      final result = await ref.read(
        deliveryDriverRegisterProvider(requestData).future,
      );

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

      // 🔥 Step 6: Continue directly without success popup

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
          'name': userData['name'] ?? name,
          'number_phone': userData['number_phone'] ?? phone,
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

  // ✅ Copy from verify page
  Future<void> _sendFcmTokenForUser(Map<String, dynamic>? userData) async {
    try {
      if (userData == null) return;

      final ready = await resolveFcmToken();
      if (ready == null) return;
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

  // ✅ Copy from verify page
  void _navigateToDeliveryHome() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const DeliveryHomePage()),
      (route) => false,
    );
  }

  // ✅ Copy from verify page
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

  InputDecoration _inputDecoration(
    String label,
    IconData icon, {
    bool isPassword = false,
    VoidCallback? onToggleVisibility,
  }) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Color(0xFF666666)),
      filled: true,
      fillColor: const Color(0xFFF8F8F8),
      prefixIcon: Icon(icon, color: const Color(0xFF666666)),
      suffixIcon: isPassword
          ? IconButton(
              icon: Icon(
                isPassword
                    ? (_obscurePassword
                          ? Icons.visibility
                          : Icons.visibility_off)
                    : (_obscureConfirmPassword
                          ? Icons.visibility
                          : Icons.visibility_off),
                color: const Color(0xFF666666),
              ),
              onPressed: onToggleVisibility,
            )
          : null,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFF0F0F0), width: 1.5),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFCFC000), width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFC63232), width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFC63232), width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Color(0xFFC63232)),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "auth_page.delivery_register_title".tr(),
          style: const TextStyle(
            color: Colors.black87,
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
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "auth_page.join_as_delivery".tr(),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w800,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "auth_page.register_delivery_subtitle".tr(),
                        style: const TextStyle(
                          fontSize: 16,
                          color: Color(0xFF666666),
                        ),
                      ),

                      const SizedBox(height: 32),

                      // Avatar Upload
                      Center(
                        child: Stack(
                          children: [
                            GestureDetector(
                              onTap: _pickImage,
                              child: CircleAvatar(
                                radius: 50,
                                backgroundColor: _imageError != null
                                    ? const Color(0xFFC63232).withOpacity(0.1)
                                    : const Color(0xFFF0F0F0),
                                backgroundImage: _avatarImage != null
                                    ? FileImage(_avatarImage!)
                                    : null,
                                child: _avatarImage == null
                                    ? Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          const Icon(
                                            Icons.camera_alt,
                                            size: 40,
                                            color: Color(0xFF666666),
                                          ),
                                          if (_imageError != null)
                                            Text(
                                              'auth_page.image_required'.tr(),
                                              style: const TextStyle(
                                                fontSize: 12,
                                                color: Color(0xFFC63232),
                                              ),
                                            ),
                                        ],
                                      )
                                    : null,
                              ),
                            ),
                            if (_avatarImage != null)
                              Positioned(
                                bottom: 0,
                                right: 0,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFCFC000),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.check,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(
                          "auth_page.upload_profile_photo".tr(),
                          style: TextStyle(
                            color: _imageError != null
                                ? const Color(0xFFC63232)
                                : const Color(0xFF666666),
                            fontWeight: _imageError != null
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      Center(
                        child: Text(
                          "auth_page.photo_hint".tr(),
                          style: TextStyle(
                            color: _imageError != null
                                ? const Color(0xFFC63232).withOpacity(0.8)
                                : const Color(0xFF666666),
                            fontSize: 12,
                          ),
                        ),
                      ),

                      if (_imageError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Center(
                            child: Text(
                              _imageError!,
                              style: const TextStyle(
                                color: Color(0xFFC63232),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),

                      const SizedBox(height: 32),

                      // Full Name
                      TextFormField(
                        controller: _nameController,
                        decoration: _inputDecoration(
                          'auth_page.full_name'.tr(),
                          Icons.person,
                        ),
                        validator: (val) {
                          if (val == null || val.isEmpty) {
                            return 'auth_page.name_required'.tr();
                          }

                          // ✅ Check for dangerous patterns in name
                          final sanitized = _sanitizeName(val);
                          if (sanitized.isEmpty) {
                            return 'auth_page.name_invalid_characters'.tr();
                          }

                          return null;
                        },
                      ),
                      const SizedBox(height: 20),

                      // WhatsApp Number
                      TextFormField(
                        controller: _whatsappController,
                        keyboardType: TextInputType.phone,
                        decoration: _inputDecoration(
                          'auth_page.whatsapp_number'.tr(),
                          Icons.phone,
                        ),
                        validator: (val) {
                          if (val == null || val.isEmpty) {
                            return 'auth_page.whatsapp_required'.tr();
                          }

                          // ✅ Use the sanitization function
                          final cleanPhone = _sanitizePhone(val);

                          if (cleanPhone.length != 10) {
                            return 'auth_page.phone_number_invalid'.tr();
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
                          'auth_page.password'.tr(),
                          Icons.lock,
                          isPassword: true,
                          onToggleVisibility: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        validator:
                            _validatePassword, // ✅ Use the proper validator
                      ),

                      const SizedBox(height: 20),

                      // Confirm Password
                      TextFormField(
                        controller: _confirmPasswordController,
                        obscureText: _obscureConfirmPassword,
                        decoration: _inputDecoration(
                          'auth_page.confirm_password'.tr(),
                          Icons.lock_outline,
                          isPassword: true,
                          onToggleVisibility: () => setState(
                            () => _obscureConfirmPassword =
                                !_obscureConfirmPassword,
                          ),
                        ),
                        validator: (val) {
                          if (val == null || val.isEmpty) {
                            return 'auth_page.confirm_password_required'.tr();
                          }
                          if (val != _passwordController.text) {
                            return 'auth_page.passwords_not_match'.tr();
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
                            backgroundColor: const Color(0xFFC63232),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 2,
                            shadowColor: const Color(
                              0xFFCFC000,
                            ).withOpacity(0.3),
                          ),
                          onPressed: _isLoading ? null : _register,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 3,
                                  ),
                                )
                              : Text(
                                  "auth_page.delivery_register_title".tr(),
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
