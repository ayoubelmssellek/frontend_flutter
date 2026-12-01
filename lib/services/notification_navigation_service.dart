import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/config/role_home_router.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/home/profile_page/client_profile_page.dart';
import 'package:food_app/pages/notifications/notifications_page.dart';
import 'package:food_app/pages/orders/order_chat_page.dart';
import 'package:food_app/pages/service_requests/client_service_requests_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/welcome/driver_download_dialog.dart';

class NotificationNavigationService {
  NotificationNavigationService._();

  /// DeliveryHomePage tabs: 0 Available | 1 Messages | 2 My Orders | 3 Profile
  static void navigateFromData({
    required GlobalKey<NavigatorState> navigatorKey,
    required Map<String, dynamic> data,
    Future<bool> Function(BuildContext context)? maintenanceGuard,
  }) {
    final screen = data['screen']?.toString().trim().toLowerCase();

    if (screen == null || screen.isEmpty) {
      return;
    }

    Future<void> navigate() async {
      final navigator = navigatorKey.currentState;
      final context = navigatorKey.currentContext;
      if (navigator == null || context == null || !context.mounted) {
        return;
      }

      if (maintenanceGuard != null && await maintenanceGuard(context)) {
        return;
      }
      if (!context.mounted) return;

      final payloadSaysDriver = data['role']?.toString() == 'driver';
      final treatAsDriver = await _shouldTreatAsDriver(payloadSaysDriver);

      if (payloadSaysDriver &&
          DriverAppMigrationConfig.isEnabled &&
          !DriverAppMigrationConfig.allowsInAppDriver) {
        await showDriverDownloadDialog(context);
        return;
      }

      switch (screen) {
        case 'home':
        case 'client_home':
        case 'main':
        case 'available_orders':
          final targetPage = await _homeForRole(
            treatAsDriver: treatAsDriver,
            deliveryInitialTab: 0,
          );
          navigator.pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => targetPage),
            (route) => false,
          );
          break;
        case 'notifications':
        case 'notification':
          navigator.push(
            MaterialPageRoute(builder: (_) => const NotificationsPage()),
          );
          break;
        case 'profile':
        case 'account':
          if (treatAsDriver) {
            final targetPage = await _homeForRole(
              treatAsDriver: true,
              deliveryInitialTab: 3,
            );
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => targetPage),
              (route) => false,
            );
          } else {
            navigator.push(
              MaterialPageRoute(builder: (_) => const ProfilePage()),
            );
          }
          break;
        case 'messages':
        case 'driver_messages':
        case 'chat_inbox':
          if (treatAsDriver) {
            final targetPage = await _homeForRole(
              treatAsDriver: true,
              deliveryInitialTab: 1,
            );
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => targetPage),
              (route) => false,
            );
          } else {
            navigator.push(
              MaterialPageRoute(builder: (_) => const NotificationsPage()),
            );
          }
          break;
        case 'my_orders':
        case 'orders':
          if (treatAsDriver) {
            final targetPage = await _homeForRole(
              treatAsDriver: true,
              deliveryInitialTab: 2,
            );
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => targetPage),
              (route) => false,
            );
          } else {
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const ClientHomePage()),
              (route) => false,
            );
          }
          break;
        case 'service_request':
        case 'service_request_chat':
          final id = int.tryParse('${data['id'] ?? ''}');
          if (id != null) {
            navigator.push(
              MaterialPageRoute(
                builder: (_) => ServiceRequestChatPage(
                  requestId: id,
                  isDriver: treatAsDriver,
                ),
              ),
            );
          } else if (treatAsDriver) {
            final targetPage = await _homeForRole(
              treatAsDriver: true,
              deliveryInitialTab: 0,
            );
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => targetPage),
              (route) => false,
            );
          } else {
            navigator.push(
              MaterialPageRoute(
                builder: (_) => const ClientServiceRequestsPage(),
              ),
            );
          }
          break;
        case 'service_requests':
          if (treatAsDriver) {
            final targetPage = await _homeForRole(
              treatAsDriver: true,
              deliveryInitialTab: 0,
            );
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => targetPage),
              (route) => false,
            );
          } else {
            navigator.push(
              MaterialPageRoute(
                builder: (_) => const ClientServiceRequestsPage(),
              ),
            );
          }
          break;
        case 'order_details':
        case 'order_accepted':
          final orderId = int.tryParse('${data['id'] ?? ''}');
          if (orderId != null) {
            final targetPage = await _homeForRole(
              treatAsDriver: treatAsDriver,
              deliveryInitialTab: treatAsDriver ? 2 : 0,
            );
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => targetPage),
              (route) => false,
            );
            unawaited(
              _openOrderChat(navigator, orderId, isDriver: treatAsDriver),
            );
          }
          break;
        case 'order_chat':
          final orderId = int.tryParse('${data['id'] ?? ''}');
          if (orderId != null) {
            unawaited(
              _openOrderChat(navigator, orderId, isDriver: treatAsDriver),
            );
          } else if (treatAsDriver) {
            final targetPage = await _homeForRole(
              treatAsDriver: true,
              deliveryInitialTab: 2,
            );
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => targetPage),
              (route) => false,
            );
          }
          break;
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigate();
    });
  }

  static Future<void> _openOrderChat(
    NavigatorState navigator,
    int orderId, {
    required bool isDriver,
  }) async {
    navigator.push(
      MaterialPageRoute(
        builder: (_) => OrderChatPage(
          orderId: orderId,
          isDriver: isDriver,
        ),
      ),
    );
  }

  static Future<bool> _shouldTreatAsDriver(bool payloadSaysDriver) async {
    if (!DriverAppMigrationConfig.allowsInAppDriver) {
      return false;
    }
    if (payloadSaysDriver) return true;
    try {
      const storage = FlutterSecureStorage();
      final hint = await storage.read(key: 'user_role_hint');
      return DriverAppMigrationConfig.isDriverSideRole(hint);
    } catch (_) {
      return false;
    }
  }

  static Future<Widget> _homeForRole({
    required bool treatAsDriver,
    int deliveryInitialTab = 0,
  }) async {
    if (treatAsDriver && DriverAppMigrationConfig.allowsInAppDriver) {
      return DeliveryHomePage(initialTab: deliveryInitialTab);
    }
    return RoleHomeRouter.homeFromSecureStorage();
  }
}
