// pages/delivery/available_orders_page.dart (Fixed)
// ignore_for_file: empty_catches

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/config/firebase_database_config.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/pages/delivery_admin_pages/admin_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/services/delivery/delivery_driver_id_resolver.dart';
import 'package:food_app/services/delivery/driver_client_tracking_flow.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import '../../models/order_model.dart';
import '../../providers/delivery_providers.dart';
import '../../services/error_handler_service.dart';
import '../../pages/auth/token_expired_page.dart';

class AvailableOrdersPage extends ConsumerStatefulWidget {
  const AvailableOrdersPage({super.key});

  @override
  ConsumerState<AvailableOrdersPage> createState() =>
      _AvailableOrdersPageState();
}

class _AvailableOrdersPageState extends ConsumerState<AvailableOrdersPage>
    with WidgetsBindingObserver {
  bool _isLoading = false;
  final Set<int> _acceptingOrderIds = {};
  final Set<int> _acceptedOrderIds = {};
  bool _hasHandledTokenNavigation = false;
  final ScrollController _scrollController = ScrollController();
  int? _currentUserId; // Add this to store current user ID
  StreamSubscription<User?>? _firebaseAuthSub;
  StreamSubscription<DatabaseEvent>? _orderEventAddedSub;
  StreamSubscription<DatabaseEvent>? _orderEventChangedSub;
  bool _orderEventsListening = false;
  int? _orderEventsListenStartedAtMs;

  void _debug(String message) {
    debugPrint('[AvailableOrdersDebug] $message');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCurrentUserId();
    _debug('init currentDriverId=$_currentUserId');
    final bootstrapped = ref.read(deliveryOrdersBootstrappedProvider);
    _debug('init bootstrapped=$bootstrapped');
    if (!bootstrapped) {
      _loadAvailableOrders();
    }
    _setupFirebaseMessaging();
    _setupRealtimeOrderEvents();
    unawaited(_drainQueuedAcceptedOrderRemovals());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _debug('app resumed: drain queued removals and reload available orders');
      unawaited(_drainQueuedAcceptedOrderRemovals());
      _loadAvailableOrders();
    }
  }

  void _loadCurrentUserId() {
    // Try currentUserProvider
    final userData = ref.read(currentUserProvider);
    if (userData.hasValue && userData.value != null) {
      final userDataMap = userData.value!['data'] as Map<String, dynamic>?;
      _currentUserId = DeliveryDriverIdResolver.fromUserData(userDataMap);
    }

    // If not found, try adminHomeStateProvider
    if (_currentUserId == null) {
      final adminState = ref.read(adminHomeStateProvider);
      if (adminState.userData != null) {
        final userDataMap =
            adminState.userData!['data'] as Map<String, dynamic>?;
        _currentUserId = DeliveryDriverIdResolver.fromUserData(userDataMap);
      }
    }

    // If not found, try deliveryHomeStateProvider
    if (_currentUserId == null) {
      final deliveryState = ref.read(deliveryHomeStateProvider);
      if (deliveryState.userData != null) {
        final userDataMap =
            deliveryState.userData!['data'] as Map<String, dynamic>?;
        _currentUserId = DeliveryDriverIdResolver.fromUserData(userDataMap);
      }
    }
    _debug('resolved currentDriverId=$_currentUserId');
  }

  void _setupFirebaseMessaging() {
    _debug('registering page FCM listeners');
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      _debug('page FCM onMessage data=${message.data}');
      _handleFcmOrderMessage(message);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _debug('page FCM onMessageOpenedApp data=${message.data}');
      _handleFcmOrderMessage(message);
    });

    FirebaseMessaging.instance.getInitialMessage().then((
      RemoteMessage? message,
    ) {
      if (message != null) {
        _debug('page FCM initialMessage data=${message.data}');
        _handleFcmOrderMessage(message);
      }
    });
  }

  void _setupRealtimeOrderEvents() {
    _debug(
      'setup RTDB authUser=${FirebaseAuth.instance.currentUser?.uid ?? 'null'}',
    );
    if (FirebaseAuth.instance.currentUser != null) {
      _startRealtimeOrderEvents();
      return;
    }

    _firebaseAuthSub?.cancel();
    _firebaseAuthSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      _debug('FirebaseAuth state changed uid=${user?.uid ?? 'null'}');
      if (user != null) {
        _startRealtimeOrderEvents();
      }
    });

    unawaited(_ensureFirebaseAuthForRealtimeEvents());
  }

  Future<void> _ensureFirebaseAuthForRealtimeEvents() async {
    try {
      if (FirebaseAuth.instance.currentUser == null) {
        _debug('signing in anonymously for RTDB');
        await FirebaseAuth.instance.signInAnonymously();
      }
      _startRealtimeOrderEvents();
    } catch (e) {
      _debug('Firebase anonymous auth failed: $e');
    }
  }

  void _startRealtimeOrderEvents() {
    if (_orderEventsListening) {
      _debug('RTDB listener already running');
      return;
    }
    _orderEventsListening = true;
    _orderEventsListenStartedAtMs = DateTime.now().millisecondsSinceEpoch;

    final eventsRef = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: FirebaseDatabaseConfig.databaseUrl,
    ).ref('delivery_order_events');
    _debug(
      'RTDB listening path=delivery_order_events url=${FirebaseDatabaseConfig.databaseUrl} startedAt=$_orderEventsListenStartedAtMs',
    );

    _orderEventAddedSub = eventsRef.onChildAdded.listen(
      (event) => _handleRealtimeOrderEvent(event, stream: 'onChildAdded'),
      onError: (error) => _debug('RTDB onChildAdded error=$error'),
    );
    _orderEventChangedSub = eventsRef.onChildChanged.listen(
      (event) => _handleRealtimeOrderEvent(event, stream: 'onChildChanged'),
      onError: (error) => _debug('RTDB onChildChanged error=$error'),
    );
  }

  void _handleRealtimeOrderEvent(
    DatabaseEvent event, {
    required String stream,
  }) {
    try {
      final value = event.snapshot.value;
      if (value is! Map) {
        _debug(
          'RTDB $stream key=${event.snapshot.key} ignored non-map value=$value',
        );
        return;
      }

      final data = Map<dynamic, dynamic>.from(value);
      final status = data['status']?.toString().toLowerCase().trim();
      final action = data['action']?.toString().toLowerCase().trim();
      final updatedAt = _parseRealtimeEventTimestamp(data);
      final orderId =
          int.tryParse(data['orderId']?.toString() ?? '') ??
          int.tryParse(data['order_id']?.toString() ?? '') ??
          int.tryParse(event.snapshot.key ?? '');

      _debug(
        'RTDB $stream key=${event.snapshot.key} orderId=$orderId status=$status action=$action updatedAt=$updatedAt data=$data',
      );

      if (_isOldRealtimeEvent(updatedAt)) {
        _debug(
          'RTDB ignored stale event orderId=$orderId updatedAt=$updatedAt listenerStartedAt=$_orderEventsListenStartedAtMs',
        );
        return;
      }

      if (orderId == null) {
        _debug('RTDB ignored event with null orderId data=$data');
        return;
      }

      if (status == 'accepted' ||
          action == 'remove_order' ||
          action == 'remove_available_order') {
        _debug('RTDB remove orderId=$orderId');
        _handleOrderAcceptedByOtherDriver(orderId);
      } else {
        _debug(
          'RTDB ignored event orderId=$orderId status=$status action=$action',
        );
      }
    } catch (e) {
      _debug('RTDB handler exception=$e');
    }
  }

  int? _parseRealtimeEventTimestamp(Map<dynamic, dynamic> data) {
    final raw =
        data['updatedAt'] ??
        data['updated_at'] ??
        data['timestamp'] ??
        data['createdAt'] ??
        data['created_at'];
    if (raw == null) return null;

    if (raw is int) return raw;
    if (raw is double) return raw.toInt();

    final text = raw.toString().trim();
    final numeric = int.tryParse(text);
    if (numeric != null) {
      return numeric < 10000000000 ? numeric * 1000 : numeric;
    }

    return DateTime.tryParse(text)?.millisecondsSinceEpoch;
  }

  bool _isOldRealtimeEvent(int? updatedAtMs) {
    final startedAt = _orderEventsListenStartedAtMs;
    if (startedAt == null || updatedAtMs == null) return false;
    return updatedAtMs < startedAt - const Duration(seconds: 30).inMilliseconds;
  }

  void _handleFcmOrderMessage(RemoteMessage message) {
    try {
      final data = message.data;
      final orderId =
          int.tryParse(data['order_id']?.toString() ?? '') ??
          int.tryParse(data['orderId']?.toString() ?? '') ??
          int.tryParse(data['id']?.toString() ?? '');
      final type = data['type']?.toString().toLowerCase().trim();
      final action = data['action']?.toString().toLowerCase().trim();
      _debug(
        'page FCM parsed orderId=$orderId type=$type action=$action data=$data',
      );

      if (orderId == null) {
        _debug('page FCM ignored null orderId data=$data');
        return;
      }

      if (type == 'order_accepted' ||
          type == 'delivery_order_accepted' ||
          action == 'remove_order' ||
          action == 'remove_available_order' ||
          action == 'order_accepted') {
        _debug('page FCM remove orderId=$orderId');
        _handleOrderAcceptedByOtherDriver(orderId);
      } else if (type == 'new_order' || action == 'add_order') {
        _debug('page FCM add orderId=$orderId');
        _handleNewOrderNotification(message, orderId);
      } else {
        _debug('page FCM ignored orderId=$orderId type=$type action=$action');
      }
    } catch (e) {
      _debug('page FCM handler exception=$e');
    }
  }

  void _handleOrderAcceptedByOtherDriver(int orderId) {
    _debug('handle accepted removal orderId=$orderId mounted=$mounted');
    if (mounted) {
      setState(() {
        _acceptedOrderIds.add(orderId);
      });

      _removeOrderImmediately(orderId);
    }
  }

  Future<void> _drainQueuedAcceptedOrderRemovals() async {
    final orderIds = await OrderAcceptedRemovalQueue.drain();
    _debug('drain queued removals ids=$orderIds mounted=$mounted');
    if (!mounted || orderIds.isEmpty) return;

    setState(() {
      _acceptedOrderIds.addAll(orderIds);
    });
    for (final orderId in orderIds) {
      _removeOrderImmediately(orderId);
    }
  }

  void _handleNewOrderNotification(RemoteMessage message, int orderId) {
    try {
      final data = message.data;
      _debug('handle new order start orderId=$orderId data=$data');

      // ✅ Extract order_number from FCM, fallback to generating it
      final orderNumber =
          int.tryParse(data['order_number']?.toString() ?? '') ??
          int.tryParse(data['order_id']?.toString() ?? '') ??
          orderId;

      // ✅ Parse createdAt from FCM if available, otherwise use current time
      DateTime? createdAt;
      if (data['created_at'] != null) {
        try {
          final timestamp = int.tryParse(data['created_at'].toString());
          if (timestamp != null) {
            createdAt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
          }
        } catch (e) {}
      }

      final order =
          Order.fromFcmData(
            id: orderId,
            orderNumber: orderNumber,
            clientId: int.tryParse(data['client_id']?.toString() ?? '0') ?? 0,
            clientName: data['client_name']?.toString() ?? 'Customer',
            clientPhone: data['client_phone']?.toString() ?? '',
            totalPrice:
                double.tryParse(data['total_price']?.toString() ?? '0') ?? 0.0,
            address: data['address']?.toString() ?? 'Unknown Address',
            items: _parseItemsFromFCM(data['items']),
            deliveryDriverId: null,
            notes: data['notes']?.toString(), // ✅ ADDED: Parse notes from FCM
          ).copyWith(
            createdAt:
                createdAt ??
                DateTime.now(), // Set createdAt for Firebase orders
          );
      _debug(
        'handle new order parsed id=${order.id} orderNumber=${order.orderNumber} client=${order.clientName} total=${order.totalPrice} items=${order.items.length}',
      );

      if (mounted) {
        ref.read(availableOrdersProvider.notifier).update((state) {
          final exists = state.any((o) => o.id == order.id);
          _debug(
            'handle new order provider before=${state.length} exists=$exists ids=${state.map((o) => o.id).join(',')}',
          );
          if (!exists) {
            final next = [order, ...state];
            _debug(
              'handle new order added orderId=${order.id} after=${next.length}',
            );
            return next;
          }
          _debug('handle new order skipped duplicate orderId=${order.id}');
          return state;
        });
      } else {
        _debug('handle new order skipped because widget not mounted');
      }
    } catch (e) {
      _debug('handle new order exception=$e data=${message.data}');
    }
  }

  // ✅ FIXED: Helper methods for parsing
  int _parseInt(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is String) return int.tryParse(value) ?? 0;
    if (value is double) return value.toInt();
    return 0;
  }

  double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  String _parseString(dynamic value) {
    if (value == null) return '';
    return value.toString();
  }

  String _parseShopAvatar(dynamic value) {
    if (value == null) return '';
    if (value is String) return value.trim();
    if (value is List && value.isNotEmpty) {
      final first = value.first;
      return first == null ? '' : first.toString().trim();
    }
    return value.toString().trim();
  }

  String _resolveImageUrl(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) {
      return '';
    }

    final normalized = rawPath.replaceAll('\\/', '/').trim();
    final fullUrl = ImageHelper.getImageUrl(normalized);
    return Uri.encodeFull(fullUrl);
  }

  // ✅ FIXED: Update _parseItemsFromFCM to return Map<String, OrderItem>
  Map<String, OrderItem> _parseItemsFromFCM(dynamic itemsData) {
    if (itemsData == null) return {};

    try {
      List<dynamic> itemsList = [];

      if (itemsData is String) {
        final parsed = json.decode(itemsData);
        if (parsed is List) itemsList = parsed;
      } else if (itemsData is List) {
        itemsList = itemsData;
      }

      final items = <String, OrderItem>{};
      for (int i = 0; i < itemsList.length; i++) {
        final item = itemsList[i];
        if (item is Map<String, dynamic>) {
          items[i.toString()] = OrderItem(
            orderItemId: _parseInt(item['order_item_id']),
            productId: _parseInt(item['product_id']),
            productName: _parseString(item['product_name']),
            productImage: _parseString(item['product_image']),
            businessOwnerId: _parseInt(item['business_owner_id']),
            businessName: _parseString(item['business_name']),
            businessLogo: _parseShopAvatar(item['shop_avatar']),
            quantity: _parseInt(item['quantity']),
            unitPrice: _parseDouble(item['unit_price']),
            price: _parseDouble(item['price']),
            totalPrice: _parseDouble(
              item['total_price'] ??
                  (_parseDouble(item['price']) * _parseInt(item['quantity'])),
            ),
            extras: _parseExtrasFromFCM(item['extras']),
          );
        }
      }

      return items;
    } catch (e) {
      return {'0': OrderItem.empty()};
    }
  }

  // ✅ ADD THIS: Parse extras from FCM data
  Map<String, OrderExtra>? _parseExtrasFromFCM(dynamic extrasData) {
    if (extrasData == null) return null;

    try {
      List<dynamic> extrasList = [];

      if (extrasData is String) {
        final parsed = json.decode(extrasData);
        if (parsed is List) extrasList = parsed;
      } else if (extrasData is List) {
        extrasList = extrasData;
      }

      final extras = <String, OrderExtra>{};
      for (int i = 0; i < extrasList.length; i++) {
        final extra = extrasList[i];
        if (extra is Map<String, dynamic>) {
          extras[i.toString()] = OrderExtra(
            orderItemId: _parseInt(extra['order_item_id']),
            productId: _parseInt(extra['product_id']),
            productName: _parseString(extra['product_name']),
            productImage: _parseString(extra['product_image']),
            quantity: _parseInt(extra['quantity']),
            unitPrice: _parseDouble(extra['unit_price']),
            price: _parseDouble(extra['price']),
          );
        }
      }

      return extras.isEmpty ? null : extras;
    } catch (e) {
      return null;
    }
  }

  void _navigateToTokenExpiredPage([String? customMessage]) {
    if (_hasHandledTokenNavigation || !mounted) return;

    _hasHandledTokenNavigation = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => TokenExpiredPage(
            message:
                customMessage ??
                _trSafe(
                  'available_orders_page.session_expired_message',
                  fallback: 'Session expired. Please log in again.',
                ),
            allowGuestMode: false,
          ),
        ),
        (route) => false,
      );
    });
  }

  void _handleTokenError(dynamic error) {
    if (ErrorHandlerService.isTokenError(error)) {
      _navigateToTokenExpiredPage(
        'Your session has expired while loading orders.',
      );
    }
  }

  Future<void> _loadAvailableOrders() async {
    if (_isLoading) {
      _debug('load available skipped already loading');
      return;
    }

    if (mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      _debug('load available start currentDriverId=$_currentUserId');
      final result = await deliveryRepo.getAvailableOrders(); // Returns Map
      _debug(
        'load available result success=${result['success']} dataType=${result['data']?.runtimeType} error=${ErrorMapper.extractMessageKey(result)}',
      );

      if (result['success'] == true) {
        final dynamic data = result['data'];
        List<Order> orders = [];

        if (data is List) {
          orders = data.cast<Order>();
        }
        _debug(
          'load available fetched=${orders.length} ids=${orders.map((o) => '${o.id}:${o.status.name}').join(',')}',
        );

        final acceptedOrders = <int>{};
        for (final order in orders) {
          if (order.status == OrderStatus.accepted) {
            acceptedOrders.add(order.id);
          }
        }

        if (mounted) {
          setState(() {
            _acceptedOrderIds.clear();
            _acceptedOrderIds.addAll(acceptedOrders);
          });
        }

        final visibleOrders = orders
            .where((order) => order.status != OrderStatus.accepted)
            .toList();
        ref.read(availableOrdersProvider.notifier).state = visibleOrders;
        _debug(
          'load available visible=${visibleOrders.length} ids=${visibleOrders.map((o) => o.id).join(',')} acceptedIds=$_acceptedOrderIds',
        );

        // // ✅ Show success message from backend if available
        // final messageKey = ErrorMapper.extractMessageKey(result);
        // if (messageKey != null && mounted) {
        //   MessageHandler.showMessage(context, messageKey);
        // }
      } else {
        // ✅ Show error from backend
        final errorKey = ErrorMapper.extractMessageKey(result);
        if (errorKey != null && mounted) {
          MessageHandler.showMessage(context, errorKey);
        } else if (mounted) {
          // ✅ Fallback to generic error key
          MessageHandler.showMessage(
            context,
            'available_orders_page.failed_to_load_orders',
          );
        }
      }
    } on DioException catch (e) {
      // ✅ Handle Dio errors
      if (mounted) {
        final errorKey = ErrorMapper.handleDioError(e);
        MessageHandler.showMessage(context, errorKey);
      }
    } on SocketException {
      // ✅ Handle network errors
      if (mounted) {
        MessageHandler.showMessage(context, 'error.no_internet');
      }
    } catch (e) {
      _handleTokenError(e);

      if (mounted && !ErrorHandlerService.isTokenError(e)) {
        final errorMessage = e.toString();
        if (errorMessage.startsWith('error.') ||
            errorMessage.startsWith('auth.errors.') ||
            errorMessage.startsWith('delivery.error.')) {
          MessageHandler.showMessage(context, errorMessage);
        } else {
          MessageHandler.showMessage(context, 'error.unknown');
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleRefresh() async {
    await _loadAvailableOrders();
  }

  // ✅ FIXED: Get unique businesses from order items
  List<String> _getUniqueBusinesses(Order order) {
    final businesses = <String>{};
    for (final item in order.items.values) {
      if (item.businessName.isNotEmpty) {
        businesses.add(item.businessName);
      }
    }
    return businesses.toList();
  }

  // ✅ FIXED: Get display text for businesses
  String _getBusinessesText(Order order) {
    final businesses = _getUniqueBusinesses(order);

    if (businesses.isEmpty) {
      return _trSafe(
        'available_orders_page.multiple_stores',
        fallback: 'Stores',
      );
    }
    if (businesses.length == 1) return businesses.first;

    return '${businesses.length} ${_trSafe('available_orders_page.stores', fallback: 'Stores')}';
  }

  Future<bool> _checkOrderStatus(int orderId) async {
    try {
      if (_acceptedOrderIds.contains(orderId)) {
        return false;
      }

      final currentOrders = ref.read(availableOrdersProvider);
      final order = currentOrders.firstWhere(
        (o) => o.id == orderId,
        orElse: () => Order.empty(),
      );

      if (order.isEmpty) {
        return false;
      }

      // Check if order is already accepted
      if (order.status == OrderStatus.accepted) {
        return false;
      }

      // IMPORTANT: Orders with deliveryDriverId == myId are assigned to me,
      // NOT accepted by others! So they should still be available for me to accept.

      return true;
    } catch (e) {
      return true;
    }
  }

  Future<void> _acceptOrder(Order order) async {
    if (_currentUserId == null) {
      if (mounted) {
        MessageHandler.showMessage(
          context,
          'available_orders_page.user_profile_not_loaded',
        );
        ref.read(adminHomeStateProvider.notifier).refreshProfile();
      }
      return;
    }

    final isStillAvailable = await _checkOrderStatus(order.id);
    if (!isStillAvailable) {
      _showOrderTakenDialog();
      return;
    }

    if (_acceptedOrderIds.contains(order.id)) {
      _showOrderTakenDialog();
      return;
    }

    if (mounted) {
      setState(() => _acceptingOrderIds.add(order.id));
    }

    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      final result = await deliveryRepo.acceptOrder(order.id, _currentUserId!);

      // ✅ FIX: Check if result['success'] is true
      if (result['success'] == true && mounted) {
        await _handleSuccessfulOrderAcceptance(order, _currentUserId!);

        // // ✅ Show success message from backend if available
        // final messageKey = ErrorMapper.extractMessageKey(result);
        // if (messageKey != null) {
        //  MessageHandler.showMessage(context, messageKey);
        //  }
      } else {
        // ✅ Show error message from backend if available
        final errorKey = ErrorMapper.extractMessageKey(result);

        if (_isOrderTakenResult(result)) {
          // Show order taken dialog immediately
          await _showOrderTakenDialog();
          if (mounted) {
            setState(() {
              _acceptedOrderIds.add(order.id);
            });
          }
          _removeOrderImmediately(order.id);
        } else {
          MessageHandler.showMessage(
            context,
            errorKey ?? 'available_orders_page.failed_to_accept_order',
          );
        }
      }
    } catch (e) {
      _debug('load available exception=$e');
      if (ErrorHandlerService.isTokenError(e)) {
        _navigateToTokenExpiredPage(
          _trSafe(
            'available_orders_page.session_expired_order_acceptance',
            fallback: 'Session expired while accepting order.',
          ),
        );
        return;
      }

      if (mounted) {
        await _handleAcceptOrderError(e, order);
      }
    } finally {
      if (mounted) {
        setState(() => _acceptingOrderIds.remove(order.id));
      }
    }
  }

  Future<void> _handleSuccessfulOrderAcceptance(
    Order order,
    int deliveryManId,
  ) async {
    if (mounted) {
      setState(() {
        _acceptedOrderIds.add(order.id);
      });
    }

    _removeOrderImmediately(order.id);

    final updatedOrder = order.copyWith(
      status: OrderStatus.accepted,
      deliveryDriverId: deliveryManId,
      acceptedDate: DateTime.now(),
    );

    ref.read(myOrdersProvider.notifier).update((state) {
      final mergedById = <int, Order>{for (final item in state) item.id: item};
      mergedById[updatedOrder.id] = updatedOrder;

      final merged = mergedById.values.toList()
        ..sort((a, b) {
          final aTime =
              a.acceptedDate ??
              a.createdAt ??
              DateTime.fromMillisecondsSinceEpoch(0);
          final bTime =
              b.acceptedDate ??
              b.createdAt ??
              DateTime.fromMillisecondsSinceEpoch(0);
          return bTime.compareTo(aTime);
        });

      return merged;
    });

    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }

    if (mounted) {
      DriverClientTrackingFlow.onDeliveryActionAfterFrame(
        context,
        ref: ref,
        orderId: order.id,
        driverId: deliveryManId,
      );
    }

    ref.read(myOrdersReloadTickProvider.notifier).state++;

    unawaited(_refreshMyOrdersAfterAccept(updatedOrder));

    if (mounted) {
      MessageHandler.showMessage(
        context,
        'available_orders_page.success.order_accepted',
        namedArgs: {'id': order.displayId.toString()},
      );
    }
  }

  Future<void> _refreshMyOrdersAfterAccept(Order optimisticOrder) async {
    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      final result = await deliveryRepo.getMyOrders();
      if (result['success'] != true) {
        return;
      }

      final dynamic data = result['data'];
      List<Order> fetchedOrders = <Order>[];

      if (data is List<Order>) {
        fetchedOrders = data;
      } else if (data is List) {
        fetchedOrders = data.whereType<Order>().toList();
      }

      final currentDriverId = _currentUserId;
      final scopedFetchedOrders = currentDriverId == null
          ? fetchedOrders
          : fetchedOrders
                .where(
                  (order) =>
                      order.deliveryDriverId == null ||
                      order.deliveryDriverId == currentDriverId,
                )
                .toList();

      final mergedById = <int, Order>{
        for (final order in scopedFetchedOrders) order.id: order,
      };

      final existing = mergedById[optimisticOrder.id];
      if (existing == null || existing.status != OrderStatus.accepted) {
        mergedById[optimisticOrder.id] = optimisticOrder;
      }

      final merged = mergedById.values.toList()
        ..sort((a, b) {
          final aTime =
              a.acceptedDate ??
              a.createdAt ??
              DateTime.fromMillisecondsSinceEpoch(0);
          final bTime =
              b.acceptedDate ??
              b.createdAt ??
              DateTime.fromMillisecondsSinceEpoch(0);
          return bTime.compareTo(aTime);
        });

      ref.read(myOrdersProvider.notifier).state = merged;
    } catch (_) {
      // Keep optimistic state if reconciliation fails.
    }
  }

  bool _isOrderTakenResult(Map<String, dynamic> result) {
    final statusCode = result['status_code'] is int
        ? result['status_code'] as int
        : int.tryParse(result['status_code']?.toString() ?? '');

    return _isOrderTakenError(
          ErrorMapper.extractMessageKey(result),
          statusCode: statusCode,
        ) ||
        _isOrderTakenError(result['data']?.toString(), statusCode: statusCode);
  }

  bool _isOrderTakenError(String? value, {int? statusCode}) {
    if (statusCode == 404 || statusCode == 409) {
      return true;
    }

    final lower = value?.toLowerCase() ?? '';
    return lower.contains('already') ||
        lower.contains('taken') ||
        lower.contains('مسبقاً') ||
        lower.contains('accepted') ||
        lower.contains('already_accepted') ||
        lower.contains('order.errors.already_accepted') ||
        lower.contains('api.not_found') ||
        lower.contains('not_found') ||
        lower.contains('not available') ||
        lower.contains('not_available') ||
        lower.contains('no longer');
  }

  Future<void> _handleAcceptOrderError(dynamic e, Order order) async {
    // Check if it's a DioException (API error)
    if (e is DioException) {
      final responseData = e.response?.data;

      // Check error message from API response
      String? errorMessage;
      if (responseData is Map<String, dynamic>) {
        errorMessage =
            responseData['error_key']?.toString() ??
            responseData['message']?.toString() ??
            responseData['error']?.toString();
      }

      if (errorMessage != null) {
        if (_isOrderTakenError(
          errorMessage,
          statusCode: e.response?.statusCode,
        )) {
          await _showOrderTakenDialog();
          if (mounted) {
            setState(() {
              _acceptedOrderIds.add(order.id);
            });
          }
          _removeOrderImmediately(order.id);
          return;
        }
      }
    }

    // Check if it's a string error
    final errorString = e.toString();

    if (_isOrderTakenError(errorString)) {
      await _showOrderTakenDialog();
      if (mounted) {
        setState(() {
          _acceptedOrderIds.add(order.id);
        });
      }
      _removeOrderImmediately(order.id);
    } else {
      if (mounted) {
        MessageHandler.showMessage(
          context,
          'available_orders_page.failed_to_accept_order',
        );
      }
    }
  }

  Future<void> _showOrderTakenDialog() async {
    await showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog(
        title: Text(
          _trSafe(
            'available_orders_page.order_already_taken',
            fallback: 'Order already taken',
          ),
        ),
        content: Text(
          _trSafe(
            'available_orders_page.order_taken_by_driver_generic',
            fallback: 'This order was accepted by another driver.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_trSafe('common.ok', fallback: 'OK')),
          ),
        ],
      ),
    ).then((_) {
      _loadAvailableOrders();
    });
  }

  void _removeOrderImmediately(int orderId) {
    final currentState = ref.read(availableOrdersProvider);
    final newState = currentState
        .where((o) => o.id != orderId && o.orderNumber != orderId)
        .toList();
    final removed = currentState.length != newState.length;
    _debug(
      'remove immediate orderId=$orderId before=${currentState.length} after=${newState.length} removed=$removed beforeIds=${currentState.map((o) => '${o.id}/${o.orderNumber}').join(',')}',
    );

    ref.read(availableOrdersProvider.notifier).state = newState;

    if (mounted) {
      setState(() {});
    }
  }

  // void _showNewOrderNotification(int orderId) {
  //   if (mounted) {
  //     MessageHandler.showMessage(
  //       context,
  //       'available_orders_page.success.new_order_available',
  //       namedArgs: {'id': orderId.toString()},
  //     );
  //   }
  // }

  void _showOrderDetails(Order order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildOrderDetailsSheet(order),
    );
  }

  // ✅ ADD THIS: Calculate total extras count for an order
  int _getTotalExtrasCount(Order order) {
    int totalExtras = 0;
    for (final item in order.items.values) {
      if (item.extras != null) {
        totalExtras += item.extras!.length;
      }
    }
    return totalExtras;
  }

  Widget _buildOrderDetailsSheet(Order order) {
    final businesses = _getUniqueBusinesses(order);
    final itemCount = order.itemCount > 0
        ? order.itemCount
        : order.topLevelItemCount;
    final isAssignedToMe =
        _currentUserId != null && order.deliveryDriverId == _currentUserId;

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.only(top: 8, bottom: 8),
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Order ${order.displayId}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // In _buildOrderDetailsSheet method, update the price container:
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade100, // Same color for all
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${order.totalPrice.toStringAsFixed(2)} MAD',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.orange, // Same color for all
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          // Order details
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Store Information
                  _buildDetailRow(
                    icon: Icons.store,
                    title: _trSafe(
                      'available_orders_page.stores',
                      fallback: 'Stores',
                    ),
                    value: _getBusinessesText(order),
                  ),
                  // Customer Info
                  _buildDetailRow(
                    icon: Icons.person,
                    title: _trSafe(
                      'available_orders_page.customer',
                      fallback: 'Customer',
                    ),
                    value: order.customerName,
                  ),
                  // Customer Phone
                  if (order.customerPhone.isNotEmpty &&
                      order.customerPhone != 'Unknown')
                    _buildDetailRow(
                      icon: Icons.phone,
                      title: _trSafe(
                        'available_orders_page.phone',
                        fallback: 'Phone',
                      ),
                      value: order.customerPhone,
                    ),
                  // Delivery Address
                  _buildDetailRow(
                    icon: Icons.location_on,
                    title: _trSafe(
                      'available_orders_page.delivery_address',
                      fallback: 'Delivery Address',
                    ),
                    value: order.address,
                  ),
                  if (order.locationName != null ||
                      order.buildingName != null ||
                      order.floor != null)
                    _buildDetailRow(
                      icon: Icons.place_outlined,
                      title: _trSafe(
                        'available_orders_page.location_details',
                        fallback: 'Location Details',
                      ),
                      value: [
                        if (order.locationName != null) order.locationName!,
                        if (order.buildingName != null)
                          'Bldg: ${order.buildingName!}',
                        if (order.floor != null) 'Fl: ${order.floor!}',
                      ].join(' • '),
                    ),
                  // ✅ ADDED: Additional Notes (if available)
                  if (order.hasNotes) ...[
                    const SizedBox(height: 12),
                    _buildDetailRow(
                      icon: Icons.note,
                      title: _trSafe(
                        'available_orders_page.additional_notes',
                        fallback: 'Additional Notes',
                      ),
                      value: order.notes!,
                    ),
                  ],
                  if (order.locationNotes != null &&
                      order.locationNotes!.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _buildDetailRow(
                      icon: Icons.info_outline,
                      title: _trSafe(
                        'available_orders_page.location_notes',
                        fallback: 'Location Notes',
                      ),
                      value: order.locationNotes!,
                    ),
                  ],
                  const SizedBox(height: 8),
                  // Show business list for multiple stores
                  if (businesses.length > 1) ...[
                    const SizedBox(height: 12),
                    Text(
                      _trSafe(
                        'available_orders_page.stores_in_order',
                        fallback: 'Stores in this order:',
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...businesses.asMap().entries.map((entry) {
                      final index = entry.key;
                      final business = entry.value;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: Colors.blue,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Center(
                                child: Text(
                                  '${index + 1}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                business,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                  const SizedBox(height: 16),
                  // Items List
                  Row(
                    children: [
                      Text(
                        _trSafe(
                          'available_orders_page.order_items',
                          fallback: 'Order Items',
                        ),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.blue.shade100),
                        ),
                        child: Text(
                          '$itemCount',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.blue,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Show explicit pack groups so drivers can see pack ownership.
                  ..._buildOrderItemsWithPacks(order),
                  // Pricing breakdown
                  if (order.subtotalPrice > 0) ...[
                    const SizedBox(height: 16),
                    const Divider(),
                    const SizedBox(height: 8),
                    _buildPriceRow(
                      _trSafe(
                        'order_details_page.subtotal',
                        fallback: 'Subtotal',
                      ),
                      '${order.subtotalPrice.toStringAsFixed(2)} MAD',
                    ),
                    if (order.discountAmount > 0)
                      _buildPriceRow(
                        _trSafe(
                          'order_details_page.discount',
                          fallback: 'Discount',
                        ),
                        '-${order.discountAmount.toStringAsFixed(2)} MAD',
                        valueColor: Colors.green,
                      ),
                    if ((order.promoCode ?? '').trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            _trSafe(
                              'order.promo_code_used',
                              fallback: 'Promo code used',
                            ),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.green.shade700,
                            ),
                          ),
                        ),
                      ),
                    _buildPriceRow(
                      _trSafe(
                        'order_details_page.delivery_fee',
                        fallback: 'Delivery Fee',
                      ),
                      '${order.deliveryFee.toStringAsFixed(2)} MAD',
                    ),
                    if (order.serviceFee > 0)
                      _buildPriceRow(
                        _trSafe(
                          'order_details_page.service_fee',
                          fallback: 'Service Fee',
                        ),
                        '${order.serviceFee.toStringAsFixed(2)} MAD',
                      ),
                    const Divider(),
                    _buildPriceRow(
                      _trSafe('order_details_page.total', fallback: 'Total'),
                      '${order.totalPrice.toStringAsFixed(2)} MAD',
                      bold: true,
                      valueColor: Colors.deepOrange,
                    ),
                  ],
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
          // Accept Button
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.grey.shade300),
            ),
            child: _buildOrderButton(
              order,
              _acceptedOrderIds.contains(order.id) ||
                  order.status == OrderStatus.accepted,
              _acceptingOrderIds.contains(order.id),
              _currentUserId != null &&
                  order.deliveryDriverId == _currentUserId,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceRow(
    String label,
    String value, {
    bool bold = false,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                color: bold ? Colors.black87 : Colors.grey.shade700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              color: valueColor ?? (bold ? Colors.black87 : Colors.black),
            ),
            textAlign: TextAlign.right,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    String? title,
    String? value,
  }) {
    final safeTitle = (title ?? '').trim().isEmpty ? '-' : title!;
    final safeValue = (value ?? '').trim().isEmpty ? '-' : value!;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: Colors.grey),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  safeTitle,
                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                ),
                const SizedBox(height: 2),
                Text(
                  safeValue,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _trSafe(
    String key, {
    String? fallback,
    Map<String, String>? namedArgs,
  }) {
    try {
      final dynamic translated = key.tr(namedArgs: namedArgs);
      if (translated is String && translated.isNotEmpty && translated != key) {
        return translated;
      }
    } catch (_) {}
    return fallback ?? key;
  }

  String _resolveStoreName(String businessName) {
    final normalized = businessName.trim();
    return normalized.isEmpty ? 'Store' : normalized;
  }

  String _formatOfferTarget(OrderItem item) {
    final type = (item.offerTargetType ?? '').trim().toLowerCase();
    final name = (item.offerTargetName ?? '').trim();

    String typeLabel;
    switch (type) {
      case 'category':
        typeLabel = _trSafe(
          'order.offer_target_category',
          fallback: 'Category',
        );
        break;
      case 'listing':
        typeLabel = _trSafe('order.offer_target_listing', fallback: 'Product');
        break;
      case 'owner':
        typeLabel = _trSafe('order.offer_target_owner', fallback: 'Store');
        break;
      default:
        typeLabel = _trSafe('order.offer_applied', fallback: 'Offer applied');
        break;
    }

    if (name.isEmpty) return typeLabel;
    return '$typeLabel: $name';
  }

  Widget _buildStoreSectionCard({
    required String storeName,
    required String storeLogoUrl,
    required List<Widget> children,
    required double subtotal,
  }) {
    final resolvedLogoUrl = _resolveImageUrl(storeLogoUrl);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE8E8E8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.deepOrange.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: resolvedLogoUrl.isNotEmpty
                      ? Image.network(
                          resolvedLogoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Icon(
                              Icons.storefront_rounded,
                              size: 18,
                              color: Colors.deepOrange,
                            );
                          },
                        )
                      : const Icon(
                          Icons.storefront_rounded,
                          size: 18,
                          color: Colors.deepOrange,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  storeName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _trSafe(
                      'available_orders_page.store_total',
                      fallback: 'Store total',
                    ),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.grey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${subtotal.toStringAsFixed(2)} MAD',
                    style: const TextStyle(
                      fontSize: 14,
                      color: Colors.deepOrange,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  List<Widget> _buildOrderItemsWithPacks(Order order) {
    final standalone = <OrderItem>[];
    final groupedByPack = <String, List<OrderItem>>{};
    final packParents = <String, OrderItem>{};
    final packOrder = <String>[];
    final storeChildren = <String, List<Widget>>{};
    final storeTotals = <String, double>{};
    final storeLogos = <String, String>{};

    void addStoreEntry({
      required String storeName,
      required String storeLogo,
      required Widget child,
      required double subtotal,
    }) {
      storeChildren.putIfAbsent(storeName, () => <Widget>[]).add(child);
      storeTotals[storeName] = (storeTotals[storeName] ?? 0) + subtotal;
      if ((storeLogos[storeName] ?? '').isEmpty &&
          storeLogo.trim().isNotEmpty) {
        storeLogos[storeName] = storeLogo;
      }
    }

    for (final item in order.itemsList) {
      if (!item.isPackItem) {
        standalone.add(item);
        continue;
      }

      final key = item.packGroupKey;
      if (!groupedByPack.containsKey(key)) {
        groupedByPack[key] = <OrderItem>[];
        packOrder.add(key);
      }

      if (item.sourceType == 'pack') {
        packParents[key] = item;
      } else {
        groupedByPack[key]!.add(item);
      }
    }

    for (final key in packOrder) {
      final packItems = groupedByPack[key] ?? const <OrderItem>[];
      final packParent = packParents[key];
      if (packParent == null) {
        continue;
      }

      addStoreEntry(
        storeName: _resolveStoreName(packParent.businessName),
        storeLogo: packParent.businessLogo,
        subtotal: packParent.subtotal,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.amber.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.inventory_2,
                    size: 16,
                    color: Colors.amber.shade800,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${_trSafe('available_orders_page.pack_label', fallback: 'Pack')}: ${packParent.packDisplayName}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ),
                  Text(
                    _trSafe(
                      'available_orders_page.pack_items_count',
                      fallback: '${packItems.length} items',
                      namedArgs: {'count': packItems.length.toString()},
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.amber.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildOrderItem(packParent, showBusinessBadge: false),
              if (packItems.isNotEmpty) const SizedBox(height: 6),
              if (packItems.isNotEmpty)
                Text(
                  _trSafe(
                    'available_orders_page.included_products',
                    fallback: 'Included products',
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
              if (packItems.isNotEmpty) const SizedBox(height: 6),
              ...packItems.map(
                (item) => _buildOrderItem(
                  item,
                  isPackChild: true,
                  showBusinessBadge: false,
                ),
              ),
            ],
          ),
        ),
      );
    }

    for (final item in standalone) {
      addStoreEntry(
        storeName: _resolveStoreName(item.businessName),
        storeLogo: item.businessLogo,
        subtotal: item.subtotal,
        child: _buildOrderItem(item, showBusinessBadge: false),
      );
    }

    return storeChildren.entries
        .map(
          (entry) => _buildStoreSectionCard(
            storeName: entry.key,
            storeLogoUrl: storeLogos[entry.key] ?? '',
            children: entry.value,
            subtotal: storeTotals[entry.key] ?? 0,
          ),
        )
        .toList();
  }

  // ✅ UPDATED: Build order item with extras grouped as children
  Widget _buildOrderItem(
    OrderItem item, {
    bool isPackChild = false,
    bool showBusinessBadge = true,
  }) {
    final hasExtras = item.extras != null && item.extras!.isNotEmpty;
    final imageUrl = _resolveImageUrl(item.productImage);
    final showChildPricing = !isPackChild;
    final hasUnitDiscount =
        item.baseUnitPrice > 0 && item.baseUnitPrice > item.finalUnitPrice;
    final hasLineDiscount = item.lineDiscountAmount > 0;
    final itemDiscountPercent = hasUnitDiscount
        ? (((item.baseUnitPrice - item.finalUnitPrice) / item.baseUnitPrice) *
                  100)
              .round()
        : 0;

    return Container(
      margin: EdgeInsets.only(bottom: isPackChild ? 6 : 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isPackChild ? Colors.white : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: isPackChild ? Border.all(color: Colors.amber.shade100) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ════════════════════════════════════════════════════════════
          // SECTION 1: Main Item Info (Image + Name + Quantity)
          // ════════════════════════════════════════════════════════════
          Row(
            children: [
              // Item image or placeholder
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  color: Colors.grey.shade200,
                ),
                child: imageUrl.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Icon(
                              Icons.fastfood,
                              color: Colors.grey.shade400,
                            );
                          },
                        ),
                      )
                    : Icon(Icons.fastfood, color: Colors.grey.shade400),
              ),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Product Name
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Quantity and Regular Price
                    if (showChildPricing)
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${item.quantity}x',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          Text(
                            '${item.unitPrice.toStringAsFixed(2)} MAD',
                            style: TextStyle(
                              color: Colors.grey.shade700,
                              fontSize: 13,
                            ),
                          ),
                          if (hasUnitDiscount)
                            Text(
                              '${item.baseUnitPrice.toStringAsFixed(2)} MAD',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade500,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                        ],
                      )
                    else
                      Text(
                        '${item.quantity}x • ${_trSafe('available_orders_page.included_in_pack', fallback: 'Included in pack')}',
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                        ),
                      ),

                    // Business Badge
                    if (showBusinessBadge && item.businessName.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.blue.shade100),
                        ),
                        child: Text(
                          item.businessName,
                          style: const TextStyle(
                            color: Colors.blue,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // Item Base Price
              if (showChildPricing)
                Flexible(
                  fit: FlexFit.loose,
                  child: Text(
                    '${item.price.toStringAsFixed(2)} MAD',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.black87,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
            ],
          ),

          // ════════════════════════════════════════════════════════════
          // SECTION 2: Offer Block (if offer exists - PROMINENT DISPLAY)
          // ════════════════════════════════════════════════════════════
          if (showChildPricing && hasLineDiscount) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.local_offer, size: 16, color: Colors.red.shade600),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _trSafe(
                            'order.offer_applied',
                            fallback: 'Offer Applied',
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.red.shade700,
                          ),
                        ),
                        if ((item.offerTargetName?.trim().isNotEmpty ??
                                false) ||
                            (item.offerTargetType?.trim().isNotEmpty ?? false))
                          Text(
                            _formatOfferTarget(item),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.red.shade600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '-${item.lineDiscountAmount.toStringAsFixed(2)} MAD',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade700,
                    ),
                  ),
                  if (itemDiscountPercent > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '-$itemDiscountPercent%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // ════════════════════════════════════════════════════════════
          // SECTION 3: Extras Block (if exists)
          // ════════════════════════════════════════════════════════════
          if (showChildPricing && hasExtras) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),

            // Extras Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(
                    Icons.add_circle_outline,
                    size: 16,
                    color: Colors.green.shade700,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _trSafe(
                    'available_orders_page.extras_label',
                    fallback: 'Extras',
                    namedArgs: {'count': item.extras!.length.toString()},
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.green.shade800,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.shade100,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    '${item.extras!.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.green.shade700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Extras List - Grouped clearly
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.green.shade100),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: item.extrasList
                    .map(
                      (extra) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: Colors.green.shade600,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${extra.quantity}x ${extra.productName}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Builder(
                              builder: (context) {
                                final hasDiscount =
                                    extra.baseUnitPrice > 0 &&
                                    extra.baseUnitPrice > extra.finalUnitPrice;
                                final baseTotal =
                                    extra.baseUnitPrice * extra.quantity;
                                final extraDiscountPercent = hasDiscount
                                    ? (((extra.baseUnitPrice -
                                                      extra.finalUnitPrice) /
                                                  extra.baseUnitPrice) *
                                              100)
                                          .round()
                                    : 0;

                                return Flexible(
                                  fit: FlexFit.loose,
                                  child: Wrap(
                                    alignment: WrapAlignment.end,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 4,
                                    runSpacing: 2,
                                    children: [
                                      Text(
                                        '+${extra.price.toStringAsFixed(2)} MAD',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.green.shade700,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        textAlign: TextAlign.right,
                                      ),
                                      if (hasDiscount)
                                        Text(
                                          '+${baseTotal.toStringAsFixed(2)} MAD',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.grey.shade500,
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                          textAlign: TextAlign.right,
                                        ),
                                      if (extraDiscountPercent > 0)
                                        Text(
                                          '(-$extraDiscountPercent%)',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.green.shade700,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),

            // Extras Total
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _trSafe(
                    'available_orders_page.extras_total',
                    fallback: 'Extras Total:',
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade700,
                  ),
                ),
                Text(
                  '+${_calculateExtrasTotal(item.extras!).toStringAsFixed(2)} MAD',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade700,
                  ),
                ),
              ],
            ),
          ],

          // ════════════════════════════════════════════════════════════
          // SECTION 4: Item Subtotal (Bottom - PROMINENT)
          // ════════════════════════════════════════════════════════════
          if (showChildPricing && (hasExtras || hasLineDiscount)) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.deepOrange.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.deepOrange.shade200),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _trSafe(
                      'available_orders_page.item_subtotal',
                      fallback: 'Item Total:',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.deepOrange.shade700,
                    ),
                  ),
                  Text(
                    '${item.subtotal.toStringAsFixed(2)} MAD',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.deepOrange.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ✅ ADD THIS: Helper method to calculate extras total
  double _calculateExtrasTotal(Map<String, OrderExtra> extras) {
    double total = 0.0;
    extras.forEach((key, extra) {
      total += extra.price;
    });
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final availableOrders = ref.watch(availableOrdersProvider);
    final visibleOrders = availableOrders.where((order) {
      return order.status != OrderStatus.accepted &&
          !_acceptedOrderIds.contains(order.id) &&
          !_acceptedOrderIds.contains(order.orderNumber);
    }).toList();

    if (_isLoading && visibleOrders.isEmpty) return _buildLoadingState();
    if (visibleOrders.isEmpty) return _buildEmptyState();

    return NotificationListener<ScrollNotification>(
      onNotification: (scrollNotification) {
        return false;
      },
      child: RefreshIndicator(
        onRefresh: _handleRefresh,
        color: Colors.deepOrange,
        backgroundColor: Colors.white,
        child: ListView.builder(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          itemCount: visibleOrders.length,
          itemBuilder: (context, index) {
            final order = visibleOrders[index];

            // Check if order is assigned to current user
            final isAssignedToMe =
                _currentUserId != null &&
                order.deliveryDriverId == _currentUserId;

            // Order is "accepted by other" only if:
            // 1. It's in our accepted list (from FCM), OR
            // 2. Status is accepted AND it's NOT assigned to me
            final isAcceptedByOther =
                _acceptedOrderIds.contains(order.id) ||
                (order.status == OrderStatus.accepted && !isAssignedToMe);

            final isAccepting = _acceptingOrderIds.contains(order.id);

            return GestureDetector(
              onTap: () => _showOrderDetails(order),
              child: _buildOrderCard(
                order,
                isAcceptedByOther,
                isAccepting,
                isAssignedToMe,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildOrderCard(
    Order order,
    bool isAcceptedByOther,
    bool isAccepting,
    bool isAssignedToMe,
  ) {
    final businesses = _getUniqueBusinesses(order);
    final int previewCount = order.itemCount > 0
        ? order.itemCount
        : order.topLevelItemCount;

    // Check if order is recent (less than 5 minutes old)
    final isLikelyNew =
        order.createdAt != null &&
        DateTime.now().difference(order.createdAt!).inMinutes < 5;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 2, // Same elevation for all cards
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: Colors.grey.shade200,
          width: 1,
        ), // Same border for all
      ),
      // Different background colors based on order status
      color: () {
        if (isAssignedToMe) {
          return Color(
            0xFFFFF8E1,
          ); // Light yellow background for assigned orders
        } else if (isLikelyNew) {
          return Colors
              .lightGreen
              .shade50; // Light green background for new orders
        } else {
          return Colors.white; // White background for regular public orders
        }
      }(),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ✅ UPDATED: Status badges - Show both "assigned" and "new" when applicable
            Row(
              children: [
                // Assigned badge - always show if order is assigned to me
                if (isAssignedToMe) ...[
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Color(
                        0xFFCFC000,
                      ), // primaryYellow for assigned badge
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star, size: 12, color: Colors.white),
                        SizedBox(width: 6),
                        Text(
                          _trSafe(
                            'available_orders_page.assigned_to_you',
                            fallback: 'Assigned to you',
                          ),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Add spacing between badges if both are shown
                if (isAssignedToMe && isLikelyNew) SizedBox(width: 8),

                // New badge - show if order is new
                if (isLikelyNew) ...[
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.new_releases, size: 12, color: Colors.blue),
                        SizedBox(width: 4),
                        Text(
                          _trSafe(
                            'available_orders_page.new_badge',
                            fallback: 'New Order',
                          ),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.blue.shade800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),

            // Add spacing after badges if any badge is shown
            if (isAssignedToMe || isLikelyNew) SizedBox(height: 10),

            // Order header - SAME STYLING FOR ALL ORDERS
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Order ${order.displayId}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.black, // Same as public orders
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.orange.shade100, // Same as public orders
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${order.totalPrice.toStringAsFixed(2)} MAD',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade800, // Same as public orders
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Store Information - SAME STYLING FOR ALL ORDERS
            Row(
              children: [
                Icon(
                  Icons.store,
                  size: 16,
                  color: Colors.grey,
                ), // Same as public orders
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _getBusinessesText(order),
                        style: TextStyle(
                          color: Colors.grey, // Same as public orders
                          fontWeight:
                              FontWeight.normal, // Same as public orders
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      // Show business badges for multiple stores - SAME AS PUBLIC ORDERS
                      if (businesses.length > 1) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          runSpacing: 2,
                          children: businesses.take(2).map((business) {
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: Colors
                                    .blue
                                    .shade50, // Same as public orders
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors
                                      .blue
                                      .shade100, // Same as public orders
                                  width: 0.5,
                                ),
                              ),
                              child: Text(
                                business,
                                style: TextStyle(
                                  fontSize: 8,
                                  color: Colors.blue, // Same as public orders
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                        ),
                        if (businesses.length > 2)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              _trSafe(
                                'available_orders_page.more_stores',
                                fallback:
                                    '+ ${(businesses.length - 2).toString()} more',
                                namedArgs: {
                                  'count': (businesses.length - 2).toString(),
                                },
                              ),
                              style: TextStyle(
                                fontSize: 8,
                                color: Colors.grey, // Same as public orders
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 4),

            // Customer Info - SAME STYLING FOR ALL ORDERS
            Row(
              children: [
                Icon(
                  Icons.person,
                  size: 16,
                  color: Colors.grey,
                ), // Same as public orders
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    order.customerName,
                    style: TextStyle(
                      color: Colors.grey, // Same as public orders
                      fontWeight: FontWeight.normal, // Same as public orders
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 4),

            // ✅ ADDED: Additional Notes preview in card (if available)
            if (order.hasNotes) ...[
              Row(
                children: [
                  Icon(Icons.note, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.notes!,
                      style: TextStyle(
                        fontSize: 12,
                        color:
                            Colors.orange.shade700, // Highlight color for notes
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
            ],

            Row(
              children: [
                Icon(
                  Icons.location_on,
                  size: 16,
                  color: Colors.grey,
                ), // Same as public orders
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    order.address,
                    style: TextStyle(
                      color: Colors.grey, // Same as public orders
                      fontWeight: FontWeight.normal, // Same as public orders
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            if (order.locationName != null ||
                order.floor != null ||
                order.buildingName != null) ...[
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(Icons.place_outlined, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      [
                        if (order.locationName != null) order.locationName!,
                        if (order.buildingName != null)
                          'Bldg: ${order.buildingName!}',
                        if (order.floor != null) 'Fl: ${order.floor!}',
                      ].join(' • '),
                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],

            if (order.locationNotes != null &&
                order.locationNotes!.trim().isNotEmpty &&
                !order.hasNotes) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.info_outline, size: 14, color: Colors.grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.locationNotes!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.orange.shade700,
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 8),

            Row(
              children: [
                Icon(Icons.shopping_bag_outlined, size: 14, color: Colors.grey),
                const SizedBox(width: 4),
                Text(
                  '$previewCount ${previewCount > 1 ? _trSafe('order.items', fallback: 'Items') : _trSafe('common.items', fallback: 'Item')}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // Order Items - SAME STYLING FOR ALL ORDERS
            if (order.items.isNotEmpty) ...[
              ...order.itemsList
                  .take(2)
                  .map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Row(
                        children: [
                          Text(
                            '${item.quantity}x ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.black, // Same as public orders
                            ),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.productName,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color:
                                        Colors.black, // Same as public orders
                                    fontWeight: FontWeight
                                        .normal, // Same as public orders
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (item.businessName.isNotEmpty &&
                                    businesses.length > 1)
                                  Text(
                                    _trSafe(
                                      'available_orders_page.from_store',
                                      fallback: 'From: ${item.businessName}',
                                      namedArgs: {'store': item.businessName},
                                    ),
                                    style: TextStyle(
                                      fontSize: 10,
                                      color:
                                          Colors.grey, // Same as public orders
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            '${item.totalPrice.toStringAsFixed(2)} MAD',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.black, // Same as public orders
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              if (previewCount > 2)
                Text(
                  _trSafe(
                    'available_orders_page.more_items',
                    fallback: '+ ${(previewCount - 2).toString()} more items',
                    namedArgs: {'count': (previewCount - 2).toString()},
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey, // Same as public orders
                  ),
                ),
              const SizedBox(height: 12),
            ],

            SizedBox(
              width: double.infinity,
              child: _buildOrderButton(
                order,
                isAcceptedByOther,
                isAccepting,
                isAssignedToMe,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderButton(
    Order order,
    bool isAcceptedByOther,
    bool isAccepting,
    bool isAssignedToMe,
  ) {
    if (isAcceptedByOther) {
      return ElevatedButton(
        onPressed: null,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.grey.shade300,
          foregroundColor: Colors.grey.shade600,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle, size: 18),
            const SizedBox(width: 8),
            Text(
              _trSafe(
                'available_orders_page.accepted_by_other_driver',
                fallback: 'Accepted by another driver',
              ),
            ),
          ],
        ),
      );
    } else if (isAccepting) {
      return ElevatedButton(
        onPressed: null,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.deepOrange,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );
    } else {
      // Available order (both assigned and public) - ORANGE BUTTON
      return ElevatedButton(
        onPressed: () => _showAcceptOrderConfirmation(order),
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.deepOrange,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(
          _trSafe(
            'available_orders_page.accept_order',
            fallback: 'Accept Order',
          ),
        ),
      );
    }
  }

  Future<void> _showAcceptOrderConfirmation(Order order) async {
    final isAssignedToMe =
        _currentUserId != null && order.deliveryDriverId == _currentUserId;

    final title = isAssignedToMe
        ? _trSafe(
            'available_orders_page.confirm_assigned_acceptance',
            fallback: 'Confirm assigned acceptance',
          )
        : _trSafe(
            'available_orders_page.confirm_acceptance',
            fallback: 'Confirm Acceptance',
          );

    final content = isAssignedToMe
        ? _trSafe(
            'available_orders_page.confirm_assigned_acceptance_msg',
            fallback:
                'Are you sure you want to accept this assigned order {id}?',
            namedArgs: {'id': order.displayId.toString()},
          )
        : _trSafe(
            'available_orders_page.confirm_acceptance_msg',
            fallback: 'Do you want to accept order {id}?',
            namedArgs: {'id': order.displayId.toString()},
          );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_trSafe('common.cancel', fallback: 'Cancel')),
          ),
          // In _showAcceptOrderConfirmation method:
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepOrange, // Same orange for all orders
              foregroundColor: Colors.white,
            ),
            child: Text(
              _trSafe('available_orders_page.accept_order', fallback: 'Accept'),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      await _acceptOrder(order);
    }
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            _trSafe(
              'available_orders_page.loading_orders',
              fallback: 'Loading available orders...',
            ),
            style: const TextStyle(fontSize: 16, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.list_alt, size: 80, color: Colors.grey),
          const SizedBox(height: 16),
          Text(
            _trSafe(
              'available_orders_page.no_available_orders',
              fallback: 'No available orders',
            ),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Colors.grey,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32.0),
            child: Text(
              _trSafe(
                'available_orders_page.no_orders_description',
                fallback: 'New delivery orders will appear here when available',
              ),
              style: const TextStyle(fontSize: 14, color: Colors.grey),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            onPressed: _isLoading ? null : _loadAvailableOrders,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepOrange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: _isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    _trSafe(
                      'available_orders_page.refresh_orders',
                      fallback: 'Refresh Orders',
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _firebaseAuthSub?.cancel();
    _orderEventAddedSub?.cancel();
    _orderEventChangedSub?.cancel();
    _scrollController.dispose();
    _hasHandledTokenNavigation = false;
    super.dispose();
  }
}
