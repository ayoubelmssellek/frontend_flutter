// ignore_for_file: empty_catches

import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/pages/auth/forgot_password_page.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/config/role_home_router.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/pages/welcome/driver_download_dialog.dart';
import 'package:food_app/services/account_ban_service.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'client_register_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/keyboard_dismiss.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _whatsappController = TextEditingController();
  final _passwordController = TextEditingController();

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _fcmToken;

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

    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.2), end: Offset.zero).animate(
          CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
        );

    _animationController.forward();

    _getFcmToken();
  }

  Future<void> _getFcmToken() async {
    try {
      _fcmToken = await resolveFcmToken();
    } catch (e) {}
  }

  @override
  void dispose() {
    _animationController.dispose();
    _whatsappController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _clearOldUserData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('current_user');
      await SecureStorage.deleteToken();

      ref.read(authStateProvider.notifier).state = false;
    } catch (e) {}
  }

  Future<void> _saveUserToLocalStorage(Map<String, dynamic> userData) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('current_user', json.encode(userData));

      final userId = userData['client_id'] ?? userData['id'];
      if (userId != null) {
        await SecureStorage.setUserId(userId.toString());
      }
    } catch (e) {}
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // ✅ SECURITY FIX: Clean phone number
      final phone = _whatsappController.text.trim().replaceAll(
        RegExp(r'[^0-9]'),
        '',
      );
      final password = _passwordController.text.trim();

      // Prefer FCM already warmed in initState; refresh once if missing.
      var fcmToken = _fcmToken;
      if (fcmToken == null || fcmToken.length < 20) {
        try {
          fcmToken = await resolveFcmToken();
          _fcmToken = fcmToken;
        } catch (_) {}
      }

      // Clear old data
      await _clearOldUserData();

      // Do not attach FCM while migration can still reject a driver — that
      // would overwrite the dedicated driver-app token. In-app driver mode
      // sends it with login so this account gets the token in the same call.
      final creds = <String, String>{
        'number_phone': phone,
        'password': password,
        if (!DriverAppMigrationConfig.isEnabled &&
            fcmToken != null &&
            fcmToken.length >= 20)
          'fcm_token': fcmToken,
      };

      final result = await ref.read(loginProvider(creds).future);

      if (result['success'] != true) {
        final errorKey = ErrorMapper.extractMessageKey(result);

        if (errorKey != null &&
            ErrorMapper.getMessageType(errorKey) == 'token_error') {
          if (mounted) {
            MessageHandler.showMessage(context, 'error.server');
          }
        } else if (errorKey == 'auth.driver_app_required' &&
            mounted &&
            DriverAppMigrationConfig.isEnabled) {
          await showDriverDownloadDialog(context);
        } else if (errorKey == 'auth.owner_portal_required' && mounted) {
          MessageHandler.showMessage(context, 'auth.owner_portal_required');
        } else if (errorKey == AccountBanService.errorKey) {
          AccountBanService.show();
        } else if (errorKey != null && mounted) {
          MessageHandler.showMessage(context, errorKey);
        } else if (mounted) {
          final message = result['message']?.toString();
          if (message != null) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(message)));
          }
        }
        return;
      }

      ref.read(authStateProvider.notifier).state = true;

      final rawUser = result['user'];
      final userData = rawUser is Map<String, dynamic>
          ? rawUser
          : (rawUser is Map
                ? Map<String, dynamic>.from(rawUser)
                : null);

      if (userData == null) {
        if (mounted) {
          MessageHandler.showMessage(context, 'error.unknown');
        }
        return;
      }

      if (AccountBanService.isBannedStatus(userData['status'])) {
        await ref.read(authRepositoryProvider).logout();
        ref.read(authStateProvider.notifier).state = false;
        AccountBanService.show();
        return;
      }

      final role =
          (userData['role_name'] ?? 'unknown').toString().toLowerCase();

      // TEMP: when migration is off, keep driver sessions in this app.
      if (DriverAppMigrationConfig.isEnabled &&
          DriverAppMigrationConfig.isDriverSideRole(role)) {
        await ref.read(authRepositoryProvider).logout();
        ref.read(authStateProvider.notifier).state = false;
        if (mounted) await showDriverDownloadDialog(context);
        return;
      }

      if (role == 'business_owner' ||
          role == 'store_owner' ||
          role == 'vendor') {
        await ref.read(authRepositoryProvider).logout();
        ref.read(authStateProvider.notifier).state = false;
        if (mounted) {
          MessageHandler.showMessage(context, 'auth.owner_portal_required');
        }
        return;
      }

      await _saveUserToLocalStorage(userData);

      if (DriverAppMigrationConfig.allowsInAppDriver &&
          DriverAppMigrationConfig.isDriverSideRole(role)) {
        ref.invalidate(deliveryHomeStateProvider);
        await _initializeDeliveryStatus(userData);
      }

      if (!DriverAppMigrationConfig.shouldSkipClientFcmRegistration(role)) {
        await _saveFcmTokenForLoggedInUser(fcmToken);
      }

      ref.invalidate(currentUserProvider);

      if (!mounted) {
        return;
      }

      _navigateBasedOnRole(role);
    } on DioException catch (e) {
      if (mounted) {
        final errorKey = ErrorMapper.handleDioError(e);
        if (errorKey == AccountBanService.errorKey) {
          AccountBanService.show();
        } else {
          MessageHandler.showMessage(context, errorKey);
        }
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

  /// Always POST /update-fcm-token for this login. The provider caches by
  /// token string, so a second account on the same phone would skip the save.
  Future<void> _saveFcmTokenForLoggedInUser(String? fcmToken) async {
    try {
      var token = fcmToken;
      if (token == null || token.length < 20) {
        token = await resolveFcmToken();
      }
      if (token == null || token.length < 20) return;
      await ref.read(authRepositoryProvider).updateFcmToken(token);
    } catch (_) {}
  }

  Future<void> _initializeDeliveryStatus(Map<String, dynamic> userData) async {
    try {
      final deliveryDriver = userData['delivery_driver'];
      if (deliveryDriver != null && deliveryDriver is Map<String, dynamic>) {
        final isActive = deliveryDriver['is_active'] == 1;
        ref.read(deliveryManStatusProvider.notifier).state = isActive
            ? DeliveryManStatus.online
            : DeliveryManStatus.offline;

        final deliveryDriverId = deliveryDriver['id'];
        if (deliveryDriverId != null) {
          ref.read(currentDeliveryManIdProvider.notifier).state =
              deliveryDriverId;
        }
      }
    } catch (_) {
      ref.read(deliveryManStatusProvider.notifier).state =
          DeliveryManStatus.offline;
    }
  }

  void _navigateBasedOnRole(String role) {
    if (!mounted) return;

    if (role == 'client' ||
        (DriverAppMigrationConfig.allowsInAppDriver &&
            DriverAppMigrationConfig.isDriverSideRole(role))) {
      AppRouter.goHome(RoleHomeRouter.homeForRole(role));
      return;
    }

    if (DriverAppMigrationConfig.isDriverSideRole(role)) {
      showDriverDownloadDialog(context);
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Unknown role')));
  }

  Future<void> _sendFcmTokenForUser(Map<String, dynamic> userData) async {
    await _saveFcmTokenForLoggedInUser(_fcmToken);
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDismissOnTap(
      child: Scaffold(
      backgroundColor: greyBg,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: SlideTransition(
          position: _slideAnimation,
          child: FadeTransition(
            opacity: _fadeAnimation,
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    const SizedBox(height: 40),
                    Column(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: AppColors.primary.withOpacity(0.1),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.primary.withOpacity(0.3),
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            Icons.lock,
                            size: 40,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          "auth_page.welcome_back",
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: Colors.black87,
                          ),
                        ).tr(),
                        const SizedBox(height: 8),
                        Text(
                          "auth_page.sign_in_to_account".tr(),
                          style: TextStyle(
                            fontSize: 16,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          // Phone Field - ✅ FIXED VALIDATOR
                          TextFormField(
                            controller: _whatsappController,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(
                              labelText: 'auth_page.whatsapp_number'.tr(),
                              labelStyle: TextStyle(
                                color: Colors.grey.shade600,
                              ),
                              prefixIcon: Icon(
                                Icons.phone,
                                color: Colors.grey.shade500,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppColors.primary,
                                ),
                              ),
                              filled: true,
                              fillColor: white,
                              hintText: 'e.g. 0644567890',
                            ),
                            validator: (val) {
                              if (val == null || val.isEmpty)
                                return 'auth_page.whatsapp_required'.tr();

                              // ✅ FIX: Clean phone before validation
                              final cleanPhone = val.trim().replaceAll(
                                RegExp(r'[^0-9]'),
                                '',
                              );

                              if (cleanPhone.length < 10)
                                return 'auth_page.invalid_phone'.tr();
                              return null;
                            },
                          ),
                          const SizedBox(height: 20),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            decoration: InputDecoration(
                              labelText: 'auth_page.password'.tr(),
                              labelStyle: TextStyle(
                                color: Colors.grey.shade600,
                              ),
                              prefixIcon: Icon(
                                Icons.lock,
                                color: Colors.grey.shade500,
                              ),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility
                                      : Icons.visibility_off,
                                  color: Colors.grey.shade500,
                                ),
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: AppColors.primary,
                                ),
                              ),
                              filled: true,
                              fillColor: white,
                            ),
                            validator: (val) {
                              if (val == null || val.isEmpty)
                                return 'auth_page.password_required'.tr();
                              if (val.length < 6)
                                return 'auth_page.password_min_length'.tr();
                              return null;
                            },
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const ForgotPasswordPage(),
                                    ),
                                  );
                                },
                                child: Text(
                                  'auth_page.forgot_password_btn'.tr(),
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            height: 56,
                            child: ElevatedButton(
                              onPressed: _isLoading ? null : _login,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(
                                      'auth_page.login'.tr(),
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 24),
                          Row(
                            children: [
                              Expanded(
                                child: Divider(color: Colors.grey.shade300),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Text(
                                  "auth_page.or".tr(),
                                  style: const TextStyle(color: Colors.grey),
                                ),
                              ),
                              Expanded(
                                child: Divider(color: Colors.grey.shade300),
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                "auth_page.no_account".tr(),
                                style: TextStyle(color: Colors.grey.shade600),
                              ),
                              TextButton(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => const RegisterPage(),
                                    ),
                                  );
                                },
                                child: Text(
                                  "auth_page.sign_up".tr(),
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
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
