import 'package:flutter/material.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/home/profile_page/client_profile_page.dart';
import 'package:food_app/pages/notifications/notifications_page.dart';

class NotificationNavigationService {
  NotificationNavigationService._();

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

      switch (screen) {
        case 'home':
        case 'client_home':
        case 'main':
          navigator.pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => const ClientHomePage()),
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
          navigator.push(
            MaterialPageRoute(builder: (_) => const ProfilePage()),
          );
          break;
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigate();
    });
  }
}
