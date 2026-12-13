import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/config/role_home_router.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/pages/home/ClientOrdersPage.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/pages/home/profile_page/client_profile_page.dart';
import 'package:food_app/widgets/home_page/client_order_details_page.dart';
import 'package:food_app/widgets/home_page/order_helpers.dart';
import 'package:food_app/pages/notifications/notifications_page.dart';
import 'package:food_app/pages/orders/order_chat_page.dart';
import 'package:food_app/pages/service_requests/client_service_requests_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/welcome/driver_download_dialog.dart';
import 'package:food_app/services/active_route.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

class NotificationNavigationService {
  NotificationNavigationService._();

  static bool _homeReady = false;
  static void Function()? _afterHome;
  static Map<String, dynamic>? _launchData;

  /// Read once, as soon as Firebase is up. A later read on Android is empty.
  static void rememberLaunchData(Map<String, dynamic> data) {
    if (data.isEmpty) return;
    _launchData = Map<String, dynamic>.from(data);
  }

  static Map<String, dynamic>? takeLaunchData() {
    final data = _launchData;
    _launchData = null;
    return data;
  }

  /// Cold start replaces the splash with home. A tap that runs before that
  /// replacement is cleared, so it waits here and runs once home is up.
  static void markHomeReady() {
    if (_homeReady) return;
    _homeReady = true;
    final run = _afterHome;
    _afterHome = null;
    run?.call();
  }

  /// DeliveryHomePage tabs: 0 Available | 1 Messages | 2 My Orders | 3 Profile
  static void navigateFromData({
    required GlobalKey<NavigatorState> navigatorKey,
    required Map<String, dynamic> data,
    Future<bool> Function(BuildContext context)? maintenanceGuard,
  }) {
    void start() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _go(
          navigatorKey: navigatorKey,
          data: data,
          maintenanceGuard: maintenanceGuard,
        );
      });
    }

    if (!_homeReady) {
      _afterHome = start;
      return;
    }
    start();
  }

  static void _go({
    required GlobalKey<NavigatorState> navigatorKey,
    required Map<String, dynamic> data,
    Future<bool> Function(BuildContext context)? maintenanceGuard,
  }) {
    var attempt = 0;
    Future<void> navigate() async {
      final navigator = navigatorKey.currentState;
      final context = navigatorKey.currentContext;
      if (navigator == null || context == null || !context.mounted) {
        if (attempt < 40) {
          attempt++;
          await Future<void>.delayed(const Duration(milliseconds: 300));
          return navigate();
        }
        return;
      }

      if (maintenanceGuard != null && await maintenanceGuard(context)) {
        return;
      }
      if (!context.mounted) return;

      final screen = _screenFor(data);
      final type = data['type']?.toString().trim().toLowerCase() ?? '';
      final storeId = _positiveInt(data, const ['store_id']);
      final payloadSaysDriver = data['role']?.toString() == 'driver' ||
          type == 'new_order' ||
          screen == 'delivery' ||
          screen == 'available_orders' ||
          screen == 'service_requests_open';
      final treatAsDriver = await _shouldTreatAsDriver(payloadSaysDriver);
      if (!context.mounted) return;

      if (payloadSaysDriver &&
          DriverAppMigrationConfig.isEnabled &&
          !DriverAppMigrationConfig.allowsInAppDriver) {
        await showDriverDownloadDialog(context);
        return;
      }

      if (storeId != null &&
          (screen == 'notifications' ||
              screen == 'notification' ||
              type == 'scheduled_notification')) {
        await openStoreProfileFromContext(context: context, storeId: storeId);
        return;
      }

      switch (screen) {
        case 'home':
        case 'client_home':
        case 'main':
          final targetPage = await _homeForRole(
            treatAsDriver: treatAsDriver,
            deliveryInitialTab: 0,
          );
          navigator.pushAndRemoveUntil(
            MaterialPageRoute(builder: (_) => targetPage),
            (route) => false,
          );
          break;
        case 'delivery':
        case 'available_orders':
        case 'service_requests':
        case 'service_requests_open':
          await _openDriverTab(navigator, 0);
          break;
        case 'notifications':
        case 'notification':
          _pushUnique(
            navigator,
            ActiveRoute.notifications,
            const NotificationsPage(),
          );
          break;
        case 'profile':
        case 'account':
          if (treatAsDriver) {
            await _openDriverTab(navigator, 3);
          } else {
            _pushUnique(navigator, ActiveRoute.profile, const ProfilePage());
          }
          break;
        case 'messages':
        case 'driver_messages':
        case 'chat_inbox':
          if (treatAsDriver) {
            await _openDriverTab(navigator, 1);
          } else {
            _pushUnique(
              navigator,
              ActiveRoute.clientChats,
              const ClientServiceRequestsPage(),
            );
          }
          break;
        case 'my_orders':
        case 'orders':
          if (treatAsDriver) {
            await _openDriverTab(navigator, 2);
          } else {
            _pushUnique(
              navigator,
              ActiveRoute.clientOrders,
              const ClientOrdersPage(),
            );
          }
          break;
        case 'service_request':
        case 'service_request_chat':
        case 'service_request_offers':
          final id = _recordId(data);
          if (id != null) {
            _pushUnique(
              navigator,
              ActiveRoute.serviceRequestChat(id),
              ServiceRequestChatPage(
                requestId: id,
                isDriver: treatAsDriver,
              ),
            );
          } else if (treatAsDriver) {
            await _openDriverTab(navigator, 0);
          } else {
            _pushUnique(
              navigator,
              ActiveRoute.clientChats,
              const ClientServiceRequestsPage(),
            );
          }
          break;
        case 'order_details':
        case 'order_accepted':
          final orderId = _recordId(data);
          if (treatAsDriver) {
            await _openDriverTab(navigator, 2);
          } else if (orderId != null) {
            final display = int.tryParse('${data['order_id'] ?? ''}');
            final order = ClientOrder.empty().copyWith(
              id: orderId,
              displayOrderId:
                  (display != null && display > 0) ? display : orderId,
              status: OrderStatus.accepted,
            );
            _pushUnique(
              navigator,
              ActiveRoute.orderDetails(orderId),
              _OpenedOrderDetails(
                routeId: ActiveRoute.orderDetails(orderId),
                order: order,
              ),
            );
          } else {
            _pushUnique(
              navigator,
              ActiveRoute.clientOrders,
              const ClientOrdersPage(),
            );
          }
          break;
        case 'order_chat':
          final orderId = _recordId(data);
          if (orderId != null) {
            unawaited(
              _openOrderChat(navigator, orderId, isDriver: treatAsDriver),
            );
          } else if (treatAsDriver) {
            await _openDriverTab(navigator, 1);
          } else {
            _pushUnique(
              navigator,
              ActiveRoute.clientChats,
              const ClientServiceRequestsPage(),
            );
          }
          break;
        default:
          _pushUnique(
            navigator,
            ActiveRoute.notifications,
            const NotificationsPage(),
          );
          break;
      }
    }

    unawaited(navigate());
  }

  static String? _screenFor(Map<String, dynamic> data) {
    final screen = data['screen']?.toString().trim().toLowerCase() ?? '';
    final type = data['type']?.toString().trim().toLowerCase() ?? '';
    const known = {
      'home',
      'client_home',
      'main',
      'available_orders',
      'delivery',
      'notifications',
      'notification',
      'profile',
      'account',
      'messages',
      'driver_messages',
      'chat_inbox',
      'my_orders',
      'orders',
      'service_request',
      'service_request_chat',
      'service_request_offers',
      'service_requests',
      'service_requests_open',
      'order_details',
      'order_accepted',
      'order_chat',
    };
    if (known.contains(screen)) return screen;
    switch (type) {
      case 'new_order':
        return 'delivery';
      case 'order_chat_message':
        return 'order_chat';
      case 'order_accepted':
        return 'order_accepted';
      case 'new_service_request':
      case 'service_request_offer_superseded':
        return 'service_requests_open';
      case 'service_request_chat_message':
      case 'service_request_offer':
      case 'service_request_claimed':
      case 'service_request_quoted':
      case 'service_request_quote_accepted':
      case 'service_request_quote_denied':
      case 'service_request_delivered':
      case 'service_request_completed':
      case 'service_request_not_received':
      case 'service_request_cancelled':
        return 'service_request_chat';
      case 'driver_account_status':
        return 'home';
      case 'scheduled_notification':
        return 'notifications';
      default:
        return null;
    }
  }

  static int? _recordId(Map<String, dynamic> data) {
    return _positiveInt(
      data,
      const ['id', 'service_request_id', 'request_id'],
    );
  }

  static int? _positiveInt(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = int.tryParse('${data[key] ?? ''}');
      if (value != null && value > 0) return value;
    }
    return null;
  }

  static Future<void> _openDriverTab(NavigatorState navigator, int tab) async {
    final targetPage = await _homeForRole(
      treatAsDriver: true,
      deliveryInitialTab: tab,
    );
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => targetPage),
      (route) => false,
    );
  }

  static void _pushUnique(NavigatorState navigator, String routeId, Widget page) {
    if (!ActiveRoute.tryOpen(routeId)) return;
    navigator.push(
      MaterialPageRoute(
        settings: RouteSettings(name: routeId),
        builder: (_) => page,
      ),
    );
  }

  static Future<void> _openOrderChat(
    NavigatorState navigator,
    int orderId, {
    required bool isDriver,
  }) async {
    _pushUnique(
      navigator,
      ActiveRoute.orderChat(orderId),
      OrderChatPage(
        orderId: orderId,
        isDriver: isDriver,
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

/// Keeps the one-back rule while the details page loads the order.
class _OpenedOrderDetails extends StatefulWidget {
  const _OpenedOrderDetails({
    required this.routeId,
    required this.order,
  });

  final String routeId;
  final ClientOrder order;

  @override
  State<_OpenedOrderDetails> createState() => _OpenedOrderDetailsState();
}

class _OpenedOrderDetailsState extends State<_OpenedOrderDetails> {
  @override
  void initState() {
    super.initState();
    ActiveRoute.enter(widget.routeId);
  }

  @override
  void dispose() {
    ActiveRoute.leave(widget.routeId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return OrderDetailsPage(
      order: widget.order,
      getUniqueStores: getUniqueStores,
      buildOrderItem: (ClientOrderItem item, bool showStoreName) =>
          const SizedBox.shrink(),
    );
  }
}
