import 'dart:async';

import 'package:flutter/material.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/home/profile_page/client_profile_page.dart';
import 'package:food_app/pages/notifications/notifications_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/client_service_requests_page.dart';
import 'package:food_app/pages/orders/order_chat_page.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';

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
        case 'service_request':
        case 'service_request_chat':
          final id = int.tryParse('${data['id'] ?? ''}');
          final isDriver = data['role']?.toString() == 'driver';
          if (id != null) {
            navigator.push(
              MaterialPageRoute(
                builder: (_) => ServiceRequestChatPage(
                  requestId: id,
                  isDriver: isDriver,
                ),
              ),
            );
          } else {
            navigator.push(
              MaterialPageRoute(builder: (_) => const ClientServiceRequestsPage()),
            );
          }
          break;
        case 'service_requests':
          // Open requests live on Available (tab 0); Messages is tab 1.
          navigator.push(
            MaterialPageRoute(
              builder: (_) => const DeliveryHomePage(initialTab: 0),
            ),
          );
          break;
        case 'order_details':
        case 'order_accepted':
          final orderId = int.tryParse('${data['id'] ?? ''}');
          if (orderId != null) {
            navigator.pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const ClientHomePage()),
              (route) => false,
            );
            unawaited(_openOrderChat(navigator, orderId, isDriver: false));
          }
          break;
        case 'order_chat':
          final orderId = int.tryParse('${data['id'] ?? ''}');
          final isDriver = data['role']?.toString() == 'driver';
          if (orderId != null) {
            unawaited(_openOrderChat(navigator, orderId, isDriver: isDriver));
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
}
