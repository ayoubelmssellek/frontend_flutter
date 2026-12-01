import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/pages/home/client_home_page.dart';

/// Shared client/driver home resolver for TEMP dual-role client builds.
///
/// REMOVE with temp driver mode: delete this file and point call sites back to
/// [ClientHomePage] only.
class RoleHomeRouter {
  RoleHomeRouter._();

  static Widget homeForRole(String? role, {int deliveryInitialTab = 0}) {
    if (DriverAppMigrationConfig.allowsInAppDriver &&
        DriverAppMigrationConfig.isDriverSideRole(role)) {
      return DeliveryHomePage(initialTab: deliveryInitialTab);
    }
    return const ClientHomePage();
  }

  static Future<Widget> homeFromSecureStorage({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) async {
    try {
      final hint = await storage.read(key: 'user_role_hint');
      return homeForRole(hint);
    } catch (_) {
      return const ClientHomePage();
    }
  }
}
