// ignore_for_file: empty_catches

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/config/role_home_router.dart';
import 'package:food_app/pages/auth/account_banned_page.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/services/account_ban_service.dart';
import 'package:food_app/providers/update_providers.dart';
import 'package:food_app/services/home_bff_coordinator.dart';
import 'package:food_app/widgets/update_dialog.dart';
import 'package:food_app/core/token_refresh_service.dart';

class AppInitializationService {
  final WidgetRef ref;
  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  static GlobalKey<NavigatorState>? navigatorKey;
  static bool _maintenanceDialogVisible = false;
  static bool _updateDialogVisible = false;

  AppInitializationService(this.ref);

  Future<AppInitializationResult> initializeApp({
    GlobalKey<NavigatorState>? navKey,
  }) async {
    try {
      if (navKey != null) {
        AppInitializationService.navigatorKey = navKey;
      }

      // Check authentication FIRST - get user to their page fast!
      final authResult = await _checkAuthenticationStatus();

      return AppInitializationResult(
        fcmToken: null,
        initialPage: authResult.initialPage,
        userData: authResult.userData,
        isLoading: false,
      );
    } catch (e) {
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

      final updateResult = await _versionCheckResult(ref);
      if (!context.mounted) return;

      if (_showMaintenanceIfBlocked(context, updateResult)) {
        return;
      }

      if (updateResult['success'] == true &&
          updateResult['update_available'] == true &&
          !_updateDialogVisible) {
        _updateDialogVisible = true;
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

  static Future<bool> blockIfMaintenanceMode(
    BuildContext context,
    dynamic ref, {
    bool refreshStatus = false,
  }) async {
    try {
      final updateResult = await _versionCheckResult(
        ref,
        refreshStatus: refreshStatus,
      );
      if (!context.mounted) return false;
      return _showMaintenanceIfBlocked(context, updateResult);
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>> _versionCheckResult(
    dynamic ref, {
    bool refreshStatus = false,
  }) {
    final future = refreshStatus
        ? ref.refresh(updateCheckProvider.future)
        : ref.read(updateCheckProvider.future);

    return future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        return {'success': false, 'update_available': false};
      },
    );
  }

  static bool _showMaintenanceIfBlocked(
    BuildContext context,
    Map<String, dynamic> updateResult,
  ) {
    if (updateResult['success'] == true &&
        updateResult['maintenance_mode'] == true &&
        updateResult['maintenance_bypass_allowed'] != true) {
      if (!_maintenanceDialogVisible) {
        _maintenanceDialogVisible = true;
        MaintenanceDialog.show(
          context,
          message: updateResult['maintenance_message'] ?? '',
        );
      }
      return true;
    }

    return false;
  }

  Future<AuthenticationResult> _checkAuthenticationStatus() async {
    try {
      await ref.read(appStartProvider.future);

      final isLogged = await _secureStorage.read(key: 'isLogged');

      if (isLogged == 'true') {
        // Instagram-style: rotate JWT on cold start if near expiry / expired.
        try {
          await TokenRefreshService.ensureFreshToken(
            refreshIfExpiresWithin: const Duration(minutes: 15),
          );
        } catch (_) {}

        final cached = await _loadCachedUserAndDetermineRoute();
        if (cached.userData != null) {
          final role =
              cached.userData!['role_name']?.toString().toLowerCase() ?? '';
          if (_isStoreOwnerRole(role) ||
              (DriverAppMigrationConfig.isEnabled &&
                  DriverAppMigrationConfig.isDriverSideRole(role))) {
            DriverAppMigrationConfig.promptAfterStart =
                DriverAppMigrationConfig.isEnabled &&
                    DriverAppMigrationConfig.isDriverSideRole(role);
            try {
              await ref.read(authRepositoryProvider).logout();
            } catch (_) {}
            return AuthenticationResult(
              initialPage: const ClientHomePage(),
              userData: null,
            );
          }
          if (AccountBanService.isBannedStatus(cached.userData!['status'])) {
            return AuthenticationResult(
              initialPage: const AccountBannedPage(),
              userData: cached.userData,
            );
          }
          // Client home loads profile via GET /home BFF — don't race GET /me.
          if (role == 'client') {
            HomeBffCoordinator.beginPrime();
          } else {
            unawaited(_refreshUserInBackground());
          }
          return cached;
        }

        return await _loadUserAndDetermineRoute();
      } else {
        return AuthenticationResult(
          initialPage: const ClientHomePage(),
          userData: null,
        );
      }
    } catch (e) {
      return AuthenticationResult(
        initialPage: const ClientHomePage(),
        userData: null,
      );
    }
  }

  Future<void> _refreshUserInBackground() async {
    try {
      final authRepo = ref.read(authRepositoryProvider);
      final userResult = await authRepo
          .getCurrentUser(
            caller: 'appInitializationService._refreshUserInBackground',
          )
          .timeout(
            const Duration(seconds: 8),
            onTimeout: () => {'success': false, 'error_key': 'error.timeout'},
          );

      if (userResult['success'] == true) {
        final userData = userResult['data'];
        await _storeUserData(userData);
        if (userData is Map &&
            AccountBanService.isBannedStatus(userData['status'])) {
          AccountBanService.show();
        }
      } else if (AccountBanService.isBannedResponse(userResult)) {
        AccountBanService.show();
      }
    } catch (e) {}
  }

  Future<AuthenticationResult> _loadUserAndDetermineRoute() async {
    try {
      final authRepo = ref.read(authRepositoryProvider);
      final userResult = await authRepo
          .getCurrentUser(
            caller: 'appInitializationService._loadUserAndDetermineRoute',
          )
          .timeout(
            const Duration(seconds: 6),
            onTimeout: () => {'success': false, 'error_key': 'error.timeout'},
          );

      if (userResult['success'] == true) {
        final userData = userResult['data'];
        final role = userData['role_name']?.toString().toLowerCase();

        if (_isStoreOwnerRole(role) ||
            (DriverAppMigrationConfig.isEnabled &&
                DriverAppMigrationConfig.isDriverSideRole(role))) {
          DriverAppMigrationConfig.promptAfterStart =
              DriverAppMigrationConfig.isEnabled &&
                  DriverAppMigrationConfig.isDriverSideRole(role);
          try {
            await ref.read(authRepositoryProvider).logout();
          } catch (_) {}
          return AuthenticationResult(
            initialPage: const ClientHomePage(),
            userData: null,
          );
        }

        if (AccountBanService.isBannedStatus(userData['status'])) {
          await _storeUserData(userData);
          return AuthenticationResult(
            initialPage: const AccountBannedPage(),
            userData: userData,
          );
        }

        final targetPage = _getPageForRole(role);

        await _storeUserData(userData);

        return AuthenticationResult(
          initialPage: targetPage,
          userData: userData,
        );
      } else {
        return await _loadCachedUserAndDetermineRoute();
      }
    } catch (e) {
      return await _loadCachedUserAndDetermineRoute();
    }
  }

  Future<AuthenticationResult> _loadCachedUserAndDetermineRoute() async {
    try {
      final raw = await _secureStorage.read(key: 'userData');
      final roleHint = await _secureStorage.read(key: 'user_role_hint');
      if (raw == null || raw.isEmpty) {
        if (roleHint != null && roleHint.isNotEmpty) {
          final targetPage = _getPageForRole(roleHint.toLowerCase());
          return AuthenticationResult(initialPage: targetPage, userData: null);
        }
        return AuthenticationResult(
          initialPage: const ClientHomePage(),
          userData: null,
        );
      }

      final decoded = json.decode(raw);
      if (decoded is! Map<String, dynamic>) {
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
      if (_isStoreOwnerRole(role) ||
          (DriverAppMigrationConfig.isEnabled &&
              DriverAppMigrationConfig.isDriverSideRole(role))) {
        DriverAppMigrationConfig.promptAfterStart =
            DriverAppMigrationConfig.isEnabled &&
                DriverAppMigrationConfig.isDriverSideRole(role);
        try {
          await ref.read(authRepositoryProvider).logout();
        } catch (_) {}
        return AuthenticationResult(
          initialPage: const ClientHomePage(),
          userData: null,
        );
      }
      if (AccountBanService.isBannedStatus(decoded['status'])) {
        return AuthenticationResult(
          initialPage: const AccountBannedPage(),
          userData: decoded,
        );
      }
      final targetPage = _getPageForRole(role);

      return AuthenticationResult(initialPage: targetPage, userData: decoded);
    } catch (_) {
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
    } catch (e) {}
  }

  bool _isStoreOwnerRole(String? role) {
    final r = (role ?? '').toLowerCase();
    return r == 'business_owner' || r == 'store_owner' || r == 'vendor';
  }

  Widget _getPageForRole(String? role) {
    // Store owners are logged out above; remaining roles use shared router.
    return RoleHomeRouter.homeForRole(role);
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
