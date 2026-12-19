import 'dart:async';
import 'dart:io' show pid;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/config/role_home_router.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/pages/home/ClientOrdersPage.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/pages/home/profile_page/client_profile_page.dart';
import 'package:food_app/widgets/home_page/client_order_details_page.dart';
import 'package:food_app/widgets/home_page/order_helpers.dart';
import 'package:food_app/pages/notifications/notifications_page.dart';
import 'package:food_app/models/order_model.dart' hide OrderStatus;
import 'package:food_app/pages/orders/order_chat_page.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/services/order_chat_local_store.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/client_service_requests_page.dart';
import 'package:food_app/pages/service_requests/create_service_request_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/pages/welcome/driver_download_dialog.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/services/active_route.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

class NotificationNavigationService {
  NotificationNavigationService._();

  static bool _homeReady = false;
  static void Function()? _afterHome;
  static Map<String, dynamic>? _launchData;
  static String? _lastTapKey;
  static DateTime? _lastTapAt;

  /// Android keeps the notification that started this process. Hot restart
  /// runs Dart again inside that same process, so the launch is claimed once.
  static Future<bool> claimProcessLaunch(String slot, String payload) async {
    final prefs = await SharedPreferences.getInstance();
    final key = 'uniqque_launch_$slot';
    final stamp = '$pid|$payload';
    if (prefs.getString(key) == stamp) return false;
    await prefs.setString(key, stamp);
    return true;
  }

  static String fcmLaunchStamp(Map<String, dynamic> data) {
    final keys = data.keys.map((key) => key.toString()).toList()..sort();
    return keys.map((key) => '$key=${data[key]}').join('&');
  }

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
      if (_sameTap(data)) return;
      unawaited(
        _go(
          navigatorKey: navigatorKey,
          data: data,
          maintenanceGuard: maintenanceGuard,
        ),
      );
    }

    if (!_homeReady) {
      _afterHome = start;
      return;
    }
    start();
  }

  /// System tray and the in-app banner both report one tap. The second
  /// push lands inside the first and locks the navigator.
  static bool _sameTap(Map<String, dynamic> data) {
    final key = [
      data['type'],
      data['screen'],
      data['id'],
      data['order_id'],
      data['store_id'],
      data['service_request_id'],
      data['request_id'],
    ].map((value) => '${value ?? ''}').join('|');
    final now = DateTime.now();
    if (_lastTapKey == key &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!) < const Duration(seconds: 2)) {
      return true;
    }
    _lastTapKey = key;
    _lastTapAt = now;
    return false;
  }

  /// A tap that brings the app back from Google Maps must wait until the
  /// activity is resumed. Navigating on the dead map surface leaves a black
  /// screen.
  static Future<void> _waitUntilAppVisible() async {
    final binding = WidgetsBinding.instance;
    final state = binding.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) {
      final done = Completer<void>();
      late final WidgetsBindingObserver observer;
      observer = _LifecycleResumeObserver(() {
        if (!done.isCompleted) done.complete();
      });
      binding.addObserver(observer);
      try {
        await done.future.timeout(const Duration(seconds: 4));
      } catch (_) {
      } finally {
        binding.removeObserver(observer);
      }
    }
    await binding.endOfFrame;
  }

  static Future<void> _go({
    required GlobalKey<NavigatorState> navigatorKey,
    required Map<String, dynamic> data,
    Future<bool> Function(BuildContext context)? maintenanceGuard,
  }) {
    var attempt = 0;
    Future<void> navigate() async {
      await _waitUntilAppVisible();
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
        if (!context.mounted) return;
        await showDriverDownloadDialog(context);
        return;
      }

      if (storeId != null &&
          (screen == 'notifications' ||
              screen == 'notification' ||
              type == 'scheduled_notification')) {
        if (!context.mounted) return;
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
          if (!navigator.mounted) return;
          AppRouter.goHome(targetPage);
          break;
        case 'delivery':
        case 'available_orders':
        case 'service_requests':
        case 'service_requests_open':
          await _openDriverTab(navigator, 0);
          break;
        case 'notifications':
        case 'notification':
          await _pushUnique(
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
            await _pushUnique(navigator, ActiveRoute.profile, const ProfilePage());
          }
          break;
        case 'messages':
        case 'driver_messages':
        case 'chat_inbox':
          if (treatAsDriver) {
            await _openDriverTab(navigator, 1);
          } else {
            await _pushUnique(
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
            await _pushUnique(
              navigator,
              ActiveRoute.clientOrders,
              const ClientOrdersPage(),
            );
          }
          break;
        case 'service_request':
        case 'service_request_chat':
          final id = _recordId(data);
          if (id != null) {
            await _pushUnique(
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
            await _pushUnique(
              navigator,
              ActiveRoute.clientChats,
              const ClientServiceRequestsPage(),
            );
          }
          break;
        case 'service_request_offers':
          final offerId = _recordId(data);
          if (treatAsDriver) {
            if (offerId != null) {
              await _pushUnique(
                navigator,
                ActiveRoute.serviceRequestChat(offerId),
                ServiceRequestChatPage(
                  requestId: offerId,
                  isDriver: true,
                ),
              );
            } else {
              await _openDriverTab(navigator, 0);
            }
          } else if (offerId != null) {
            await _openClientDriverSearch(context, offerId);
          } else {
            await _pushUnique(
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
            await _pushUnique(
              navigator,
              ActiveRoute.orderDetails(orderId),
              _OpenedOrderDetails(
                routeId: ActiveRoute.orderDetails(orderId),
                order: order,
              ),
            );
          } else {
            await _pushUnique(
              navigator,
              ActiveRoute.clientOrders,
              const ClientOrdersPage(),
            );
          }
          break;
        case 'order_chat':
          final orderId = _recordId(data);
          if (orderId != null) {
            await _openOrderChat(
              navigator,
              orderId,
              isDriver: treatAsDriver,
              data: data,
            );
          } else if (treatAsDriver) {
            await _openDriverTab(navigator, 1);
          } else {
            await _pushUnique(
              navigator,
              ActiveRoute.clientChats,
              const ClientServiceRequestsPage(),
            );
          }
          break;
        default:
          await _pushUnique(
            navigator,
            ActiveRoute.notifications,
            const NotificationsPage(),
          );
          break;
      }
    }

    return navigate();
  }

  static String? _screenFor(Map<String, dynamic> data) {
    final screen = data['screen']?.toString().trim().toLowerCase() ?? '';
    final type = data['type']?.toString().trim().toLowerCase() ?? '';
    final role = data['role']?.toString().trim().toLowerCase() ?? '';
    // The request stays open until the client picks the driver. Accepting
    // the client's price and sending another price both land on that page.
    if (role != 'driver' &&
        (type == 'service_request_offer' ||
            type == 'service_request_claimed' ||
            type == 'service_request_quoted')) {
      return 'service_request_offers';
    }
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
      case 'service_request_offer':
        return 'service_request_offers';
      case 'service_request_chat_message':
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
    if (!navigator.mounted) return;
    AppRouter.goHome(targetPage);
  }

  static Future<void> _pushUnique(
    NavigatorState navigator,
    String routeId,
    Widget page,
  ) async {
    if (!ActiveRoute.tryOpen(routeId)) return;
    if (!navigator.mounted) {
      ActiveRoute.cancelOpen(routeId);
      return;
    }
    AppRouter.pushPage(page);
  }

  static Future<void> _openClientDriverSearch(
    BuildContext context,
    int id,
  ) async {
    final routeId = ActiveRoute.serviceRequestOffers(id);
    if (!ActiveRoute.tryOpen(routeId)) return;

    var request = ServiceRequestModel(
      id: id,
      publicId: '',
      description: '',
      status: 'open',
    );
    try {
      final shown = await ProviderScope.containerOf(
        context,
        listen: false,
      ).read(serviceRequestRepositoryProvider).show(id);
      if (shown['request'] is ServiceRequestModel) {
        request = shown['request'] as ServiceRequestModel;
      }
    } catch (_) {}

    if (!context.mounted) {
      ActiveRoute.cancelOpen(routeId);
      return;
    }
    AppRouter.pushPage(
      _OpenedDriverSearch(routeId: routeId, request: request),
    );
  }

  static Future<void> _openOrderChat(
    NavigatorState navigator,
    int orderId, {
    required bool isDriver,
    required Map<String, dynamic> data,
  }) async {
    final header = await _orderChatHeader(
      navigator,
      orderId,
      isDriver: isDriver,
      data: data,
    );
    await _pushUnique(
      navigator,
      ActiveRoute.orderChat(orderId),
      OrderChatPage(
        orderId: orderId,
        isDriver: isDriver,
        peerName: header.$1,
        orderLabel: header.$2,
      ),
    );
  }

  /// Driver header is the client name. The messages list already has it.
  static Future<(String?, String?)> _orderChatHeader(
    NavigatorState navigator,
    int orderId, {
    required bool isDriver,
    required Map<String, dynamic> data,
  }) async {
    var name = _usableName('${data['peer_name'] ?? ''}');
    var label = _orderNumberLabel('${data['order_id'] ?? ''}');
    if (!isDriver) return (name, label);

    final cached = await _cachedDriverOrder(orderId);
    final live = cached ?? await _fetchedDriverOrder(navigator, orderId);
    if (live != null) {
      name ??= _usableName(live.customerName);
      final cachedLabel = live.displayId.trim();
      if (cachedLabel.isNotEmpty && cachedLabel != '#') {
        label = cachedLabel;
      }
    }
    return (name, label);
  }

  static Future<Order?> _cachedDriverOrder(int orderId) async {
    final store = OrderChatLocalStore.instance;
    final lists = await Future.wait([
      store.loadDriverInbox(),
      store.loadDriverMine(),
    ]);
    for (final list in lists) {
      for (final order in list) {
        if (order.id == orderId) return order;
      }
    }
    return null;
  }

  static Future<Order?> _fetchedDriverOrder(
    NavigatorState navigator,
    int orderId,
  ) async {
    if (!navigator.mounted) return null;
    try {
      final repo = ProviderScope.containerOf(
        navigator.context,
      ).read(deliveryRepositoryProvider);
      final result = await repo.getMyOrders(
        page: 1,
        perPage: 30,
        chatInbox: true,
      );
      if (result['success'] != true) return null;
      final data = result['data'];
      if (data is! List) return null;
      for (final item in data) {
        if (item is Order && item.id == orderId) return item;
      }
    } catch (_) {}
    return null;
  }

  static String? _usableName(String raw) {
    final name = raw.trim();
    if (name.isEmpty || name == 'N/A') return null;
    return name;
  }

  static String? _orderNumberLabel(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return null;
    return value.startsWith('#') ? value : '#$value';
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

/// A driver price opens the search page, and Back leaves it once.
class _OpenedDriverSearch extends StatefulWidget {
  const _OpenedDriverSearch({
    required this.routeId,
    required this.request,
  });

  final String routeId;
  final ServiceRequestModel request;

  @override
  State<_OpenedDriverSearch> createState() => _OpenedDriverSearchState();
}

class _OpenedDriverSearchState extends State<_OpenedDriverSearch> {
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
    return ServiceRequestWaitingPage(request: widget.request);
  }
}

class _LifecycleResumeObserver with WidgetsBindingObserver {
  _LifecycleResumeObserver(this.onResumed);

  final VoidCallback onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResumed();
  }
}
