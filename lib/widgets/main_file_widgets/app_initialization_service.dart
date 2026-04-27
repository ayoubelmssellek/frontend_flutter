// ignore_for_file: empty_catches

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/pages/delivery_admin_pages/admin_home_page.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/update_providers.dart';
import 'package:food_app/widgets/update_dialog.dart';

class AppInitializationService {
  final WidgetRef ref;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();
  final Stopwatch _watch = Stopwatch()..start();

  static GlobalKey<NavigatorState>? navigatorKey;

  AppInitializationService(this.ref);

  void _logFlow(String message) {
    if (kDebugMode) {
      debugPrint('[INIT_FLOW +${_watch.elapsedMilliseconds}ms] $message');
    }
  }

  Future<AppInitializationResult> initializeApp({
    GlobalKey<NavigatorState>? navKey,
  }) async {
    try {
      _logFlow('initializeApp start');
      if (navKey != null) {
        AppInitializationService.navigatorKey = navKey;
        _logFlow('navigator key registered');
      }

      // Check authentication FIRST - get user to their page fast!
      final authResult = await _checkAuthenticationStatus();
      _logFlow(
        'initializeApp resolved page=${authResult.initialPage.runtimeType}',
      );

      return AppInitializationResult(
        fcmToken: null,
        initialPage: authResult.initialPage,
        userData: authResult.userData,
        isLoading: false,
      );
    } catch (e) {
      _logFlow('initializeApp fallback to client due to error: $e');
      return AppInitializationResult(
        fcmToken: null,
        initialPage: const ClientHomePage(),
        userData: null,
        isLoading: false,
      );
    }
  }

  // ✅ NEW: Check for updates AFTER user is on their page
  static Future<void> checkForUpdatesAfterNavigation(
    BuildContext context,
    WidgetRef ref,
  ) async {
    try {
      // Wait a bit for page to settle
      await Future.delayed(const Duration(milliseconds: 1000));

      final updateResult = await ref
          .read(updateCheckProvider.future)
          .timeout(
            const Duration(seconds: 5),
            onTimeout: () {
              return {'success': false, 'update_available': false};
            },
          );

      if (updateResult['success'] == true &&
          updateResult['update_available'] == true) {
        UpdateDialog.show(
          context,
          latestVersion: updateResult['latest_version'] ?? '1.0.0',
          updateUrl: updateResult['update_url'] ?? '',
          isForceUpdate: updateResult['force_update'] ?? false,
          releaseNotes: updateResult['release_notes'] ?? '',
        );
      }
    } catch (e) {
      // Silent fail
    }
  }

  Future<AuthenticationResult> _checkAuthenticationStatus() async {
    try {
      _logFlow('checkAuthenticationStatus start');
      await ref.read(appStartProvider.future);
      _logFlow('appStartProvider completed');

      final isLogged = await _secureStorage.read(key: 'isLogged');
      _logFlow('secureStorage isLogged=$isLogged');

      if (isLogged == 'true') {
        final cached = await _loadCachedUserAndDetermineRoute();
        _logFlow(
          'cached route page=${cached.initialPage.runtimeType}, hasUserData=${cached.userData != null}',
        );
        if (cached.userData != null) {
          unawaited(_refreshUserInBackground());
          _logFlow(
            'using cached route immediately + started background refresh',
          );
          return cached;
        }

        _logFlow('no cached userData, falling back to network route');
        return await _loadUserAndDetermineRoute();
      } else {
        _logFlow('guest flow -> ClientHomePage');
        return AuthenticationResult(
          initialPage: const ClientHomePage(),
          userData: null,
        );
      }
    } catch (e) {
      _logFlow('checkAuthenticationStatus error, fallback to client: $e');
      return AuthenticationResult(
        initialPage: const ClientHomePage(),
        userData: null,
      );
    }
  }

  Future<void> _refreshUserInBackground() async {
    try {
      _logFlow('background user refresh start');
      final authRepo = ref.read(authRepositoryProvider);
      final userResult = await authRepo
          .getCurrentUser(caller: 'appInitializationService._refreshUserInBackground')
          .timeout(
        const Duration(seconds: 8),
        onTimeout: () => {'success': false, 'error_key': 'error.timeout'},
      );

      if (userResult['success'] == true) {
        final userData = userResult['data'];
        final role = userData['role_name']?.toString().toLowerCase();
        _logFlow('background user refresh success role=$role');

        if (role == 'delivery_driver' ||
            role == 'delivery_man' ||
            role == 'delivery') {
          _setDeliveryManId(userData);
        }

        await _storeUserData(userData);
        _logFlow('background user data persisted');
      } else {
        _logFlow('background user refresh failed: ${userResult['error_key']}');
      }
    } catch (e) {
      _logFlow('background user refresh exception: $e');
    }
  }

  Future<AuthenticationResult> _loadUserAndDetermineRoute() async {
    try {
      _logFlow('network route check start');
      final authRepo = ref.read(authRepositoryProvider);
      final userResult = await authRepo
          .getCurrentUser(caller: 'appInitializationService._loadUserAndDetermineRoute')
          .timeout(
        const Duration(seconds: 6),
        onTimeout: () => {'success': false, 'error_key': 'error.timeout'},
      );

      if (userResult['success'] == true) {
        final userData = userResult['data'];
        final role = userData['role_name']?.toString().toLowerCase();
        _logFlow('network user fetch success role=$role');

        final targetPage = _getPageForRole(role);
        _logFlow('network route selected page=${targetPage.runtimeType}');

        if (role == 'delivery_driver' ||
            role == 'delivery_man' ||
            role == 'delivery') {
          _setDeliveryManId(userData);
        }

        await _storeUserData(userData);
        _logFlow('network user data persisted');

        return AuthenticationResult(
          initialPage: targetPage,
          userData: userData,
        );
      } else {
        _logFlow('network user fetch failed -> cached fallback');
        return await _loadCachedUserAndDetermineRoute();
      }
    } catch (e) {
      _logFlow('network route check exception -> cached fallback: $e');
      return await _loadCachedUserAndDetermineRoute();
    }
  }

  Future<AuthenticationResult> _loadCachedUserAndDetermineRoute() async {
    try {
      _logFlow('cached route check start');
      final raw = await _secureStorage.read(key: 'userData');
      final roleHint = await _secureStorage.read(key: 'user_role_hint');
      _logFlow(
        'cached storage values: hasUserData=${raw != null && raw.isNotEmpty}, roleHint=$roleHint',
      );
      if (raw == null || raw.isEmpty) {
        if (roleHint != null && roleHint.isNotEmpty) {
          final targetPage = _getPageForRole(roleHint.toLowerCase());
          _logFlow(
            'cached route from roleHint=$roleHint -> ${targetPage.runtimeType}',
          );
          return AuthenticationResult(initialPage: targetPage, userData: null);
        }
        _logFlow('cached route empty -> client page');
        return AuthenticationResult(
          initialPage: const ClientHomePage(),
          userData: null,
        );
      }

      final decoded = json.decode(raw);
      if (decoded is! Map<String, dynamic>) {
        _logFlow('cached userData invalid json shape -> client page');
        return AuthenticationResult(
          initialPage: const ClientHomePage(),
          userData: null,
        );
      }

      final roleFromHint = roleHint?.toLowerCase();
      final roleFromData =
          decoded['role_name']?.toString().toLowerCase() ??
          decoded['role']?.toString().toLowerCase();

      // Role hint is written on successful login/register and is safer
      // than cached profile when accounts switch on the same device.
      final role = (roleFromHint != null && roleFromHint.isNotEmpty)
          ? roleFromHint
          : roleFromData;
      final targetPage = _getPageForRole(role);
      _logFlow(
        'cached route resolved role=$role (hint=$roleFromHint data=$roleFromData) -> ${targetPage.runtimeType}',
      );

      if (role == 'delivery_driver' ||
          role == 'delivery_man' ||
          role == 'delivery') {
        _setDeliveryManId(decoded);
      }

      return AuthenticationResult(initialPage: targetPage, userData: decoded);
    } catch (_) {
      _logFlow('cached route exception -> client page');
      return AuthenticationResult(
        initialPage: const ClientHomePage(),
        userData: null,
      );
    }
  }

  Future<void> _storeUserData(Map<String, dynamic> userData) async {
    try {
      final roleName =
          userData['role_name']?.toString().toLowerCase() ??
          userData['role']?.toString().toLowerCase();
      await _secureStorage.write(key: 'userData', value: json.encode(userData));
      await _secureStorage.write(key: 'isLogged', value: 'true');
      if (roleName != null && roleName.isNotEmpty) {
        await _secureStorage.write(key: 'user_role_hint', value: roleName);
      }
      _logFlow('storeUserData completed role=$roleName');
    } catch (e) {}
  }

  Widget _getPageForRole(String? role) {
    switch (role) {
      case 'client':
        return const ClientHomePage();
      case 'delivery_driver':
      case 'delivery_man':
      case 'delivery':
        return const DeliveryHomePage(initialTab: 0);
      case 'delivery_admin':
        return const AdminHomePage();
      default:
        return const ClientHomePage();
    }
  }

  void _setDeliveryManId(Map<String, dynamic> userData) {
    final deliveryDriverId = userData['delivery_driver_id'];
    if (deliveryDriverId != null) {
      ref.read(currentDeliveryManIdProvider.notifier).state = deliveryDriverId;
    }
  }

  static void handleNavigation() {
    if (navigatorKey?.currentState?.mounted == true) {}
  }
}

class AppInitializationResult {
  final String? fcmToken;
  final Widget initialPage;
  final Map<String, dynamic>? userData;
  final bool isLoading;

  AppInitializationResult({
    required this.fcmToken,
    required this.initialPage,
    required this.userData,
    required this.isLoading,
  });
}

class AuthenticationResult {
  final Widget initialPage;
  final Map<String, dynamic>? userData;

  AuthenticationResult({required this.initialPage, required this.userData});
}
