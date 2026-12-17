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
import 'package:food_app/router/app_router.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/theme/system_inset.dart';
import 'package:food_app/pages/delivery/delivery_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/services/delivery/delivery_driver_id_resolver.dart';
import 'package:food_app/services/delivery/driver_client_tracking_flow.dart';
import '../../models/order_model.dart';
import '../../services/error_handler_service.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/core/token_refresh_service.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/gift_delivery_info.dart';
import 'package:food_app/widgets/gift_delivery_banner.dart';
import 'package:food_app/pages/delivery/widgets/available_open_requests_section.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/delivery/widgets/available_orders_list_shell.dart';
import 'package:food_app/pages/delivery/widgets/available_orders_states.dart';
import 'package:geolocator/geolocator.dart';
import 'package:food_app/utils/promo_pricing.dart';
import 'package:food_app/utils/whole_dirham.dart';


class AvailableOrdersPage extends ConsumerStatefulWidget {
  const AvailableOrdersPage({super.key});

  @override
  ConsumerState<AvailableOrdersPage> createState() =>
      _AvailableOrdersPageState();
}

class _AvailableOrdersPageState extends ConsumerState<AvailableOrdersPage>
    with WidgetsBindingObserver {
  bool _isLoading = false;
  bool _reloadQueued = false;
  final Set<int> _acceptingOrderIds = {};
  final Set<int> _acceptedOrderIds = {};
  bool _hasHandledTokenNavigation = false;
  final ScrollController _scrollController = ScrollController();
  int? _currentUserId; // Add this to store current user ID
  StreamSubscription<User?>? _firebaseAuthSub;
  StreamSubscription<DatabaseEvent>? _orderEventAddedSub;
  StreamSubscription<DatabaseEvent>? _orderEventChangedSub;
  StreamSubscription<DatabaseEvent>? _srOpenEventAddedSub;
  StreamSubscription<DatabaseEvent>? _srOpenEventChangedSub;
  StreamSubscription<RemoteMessage>? _fcmOnMessageSub;
  StreamSubscription<RemoteMessage>? _fcmOnMessageOpenedSub;
  bool _orderEventsListening = false;
  int? _orderEventsListenStartedAtMs;
  Timer? _apiFallbackTimer;
  bool _rtdbLive = false;
  final Set<int> _openedAcceptedServiceChatIds = {};
  bool _firstListsReady = false;

  void _debug(String message) {}

  void _startApiFallback() {
    if (_apiFallbackTimer != null || _rtdbLive) return;
    _debug('API fallback START (Firebase down)');
    _apiFallbackTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted || _rtdbLive) {
        _stopApiFallback();
        return;
      }
      unawaited(_loadAvailableOrders());
      unawaited(_reloadOpenServiceRequests());
    });
  }

  void _stopApiFallback() {
    if (_apiFallbackTimer != null) {
      _debug('API fallback STOP');
    }
    _apiFallbackTimer?.cancel();
    _apiFallbackTimer = null;
  }

  void _markRtdbLive() {
    if (_rtdbLive) return;
    _rtdbLive = true;
    _stopApiFallback();
  }

  Map<String, dynamic> _parseFcmJsonMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is String && value.trim().isNotEmpty) {
      try {
        final decoded = json.decode(value);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return const <String, dynamic>{};
  }

  List<dynamic> _parseFcmJsonList(dynamic value) {
    if (value is List) return value;
    if (value is String && value.trim().isNotEmpty) {
      try {
        final decoded = json.decode(value);
        if (decoded is List) return decoded;
      } catch (_) {}
    }
    return const <dynamic>[];
  }

  List<dynamic> _itemsForLiveCard(Map<String, dynamic> data) {
    final items = _parseFcmJsonList(data['items']);
    if (_itemsIncludeStoreName(items)) return items;

    final stores = _parseBusinessStores(data['business_names']);
    if (stores.isEmpty) return items;
    return [
      for (final store in stores)
        {
          'business_name': store['name'],
          'business_latitude': store['latitude'],
          'business_longitude': store['longitude'],
          'source_type': 'store_label',
          'quantity': 1,
        },
    ];
  }

  bool _itemsIncludeStoreName(List<dynamic> items) {
    for (final item in items) {
      if (item is! Map) continue;
      final name = (item['business_name'] ?? '').toString().trim();
      if (name.isNotEmpty &&
          name != 'Unknown Store' &&
          name != 'N/A' &&
          name != 'Stores') {
        return true;
      }
    }
    return false;
  }

  List<Map<String, dynamic>> _parseBusinessStores(dynamic raw) {
    final stores = <Map<String, dynamic>>[];
    final seen = <String>{};

    void addStore(String name, {dynamic latitude, dynamic longitude}) {
      final text = name.trim();
      if (text.isEmpty ||
          text == 'Unknown Store' ||
          text == 'N/A' ||
          text == 'Stores' ||
          seen.contains(text)) {
        return;
      }
      seen.add(text);
      stores.add({
        'name': text,
        'latitude': latitude,
        'longitude': longitude,
      });
    }

    void addValue(dynamic value) {
      if (value is Map) {
        addStore(
          (value['name'] ?? value['business_name'] ?? '').toString(),
          latitude: value['latitude'] ?? value['business_latitude'],
          longitude: value['longitude'] ?? value['business_longitude'],
        );
        return;
      }
      addStore(value?.toString() ?? '');
    }

    if (raw is List) {
      for (final value in raw) {
        addValue(value);
      }
      return stores;
    }
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty) return stores;
    try {
      final decoded = json.decode(text);
      if (decoded is List) {
        for (final value in decoded) {
          addValue(value);
        }
        return stores;
      }
    } catch (_) {}
    for (final part in text.split('·')) {
      addStore(part);
    }
    return stores;
  }

  Map<String, dynamic> _buildNotificationOrderJson(
    Map<String, dynamic> data, {
    required int databaseOrderId,
    required int orderNumber,
    required Map<String, dynamic> pricing,
  }) {
    final createdAt = _parseNotificationDate(data['created_at']);
    return {
      'id': databaseOrderId,
      'order_id': orderNumber.toString(),
      'delivery_driver_id': data['delivery_driver_id'],
      'client_id': data['client_id'],
      'client_name': data['client_name'],
      'number_phone': data['number_phone'] ?? data['client_phone'],
      'client_phone': data['client_phone'],
      'status': data['status'] ?? 'pending',
      'total_price': pricing['total_price'] ?? data['total_price'],
      'address': data['address'],
      'location_name': data['location_name'],
      'floor': data['floor'],
      'building_name': data['building_name'],
      'location_notes': data['location_notes'],
      'is_gift': data['is_gift'],
      'recipient_name': data['recipient_name'],
      'recipient_phone': data['recipient_phone'],
      'latitude': data['latitude'],
      'longitude': data['longitude'],
      'enable_driver_tracking': data['enable_driver_tracking'],
      'created_at': createdAt?.toIso8601String(),
      'updated_at': _parseNotificationDate(
        data['updated_at'],
      )?.toIso8601String(),
      'pricing': pricing.isNotEmpty
          ? pricing
          : {
              'subtotal_price': data['subtotal_price'],
              'discount_amount': data['discount_amount'],
              'delivery_fee': data['delivery_fee'],
              'service_fee': data['service_fee'],
              'collect_fee': data['collect_fee'],
              'total_price': data['total_price'],
              'promo_code': data['promo_code'],
              'promo_discount': data['promo_discount'],
              'promo_scope': data['promo_scope'],
              'promo_store_name': data['promo_store_name'],
              'item_offer_discount': data['item_offer_discount'],
            },
      'items': _itemsForLiveCard(data),
      'item_count': data['item_count'],
      'notes': data['notes'],
    };
  }

  int? _parseNotificationDatabaseOrderId(Map<String, dynamic> data) {
    return int.tryParse(data['id']?.toString() ?? '') ??
        int.tryParse(data['database_id']?.toString() ?? '') ??
        int.tryParse(data['order_database_id']?.toString() ?? '') ??
        int.tryParse(data['orderId']?.toString() ?? '') ??
        int.tryParse(data['order_id']?.toString() ?? '');
  }

  int _parseNotificationOrderNumber(
    Map<String, dynamic> data,
    int databaseOrderId,
  ) {
    return int.tryParse(data['order_number']?.toString() ?? '') ??
        int.tryParse(data['order_id']?.toString() ?? '') ??
        databaseOrderId;
  }

  DateTime? _parseNotificationDate(dynamic value) {
    if (value == null) return null;
    final text = value.toString().trim();
    if (text.isEmpty) return null;

    final numeric = int.tryParse(text);
    if (numeric != null) {
      return DateTime.fromMillisecondsSinceEpoch(
        numeric < 10000000000 ? numeric * 1000 : numeric,
      );
    }

    return DateTime.tryParse(text);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCurrentUserId();
    _debug('init currentDriverId=$_currentUserId');
    final bootstrapped = ref.read(deliveryOrdersBootstrappedProvider);
    _debug('init bootstrapped=$bootstrapped');
    _setupFirebaseMessaging();
    _setupRealtimeOrderEvents();
    unawaited(_prepareFirstLists(bootstrapped: bootstrapped));
  }

  /// Store orders and service requests land on the first paint together.
  Future<void> _prepareFirstLists({required bool bootstrapped}) async {
    final requestsReady =
        ref.read(openServiceRequestsProvider.notifier).hasLoaded;
    final pending = <Future<void>>[];
    if (!bootstrapped) pending.add(_loadAvailableOrders());
    if (!requestsReady) pending.add(_reloadOpenServiceRequests());
    if (pending.isNotEmpty) {
      await Future.wait(pending);
    }
    if (mounted) setState(() => _firstListsReady = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _debug('app resumed: reload available orders');
      _loadAvailableOrders();
      unawaited(_reloadOpenServiceRequests());
    }
  }

  void _loadCurrentUserId() {
    // Try currentUserProvider
    final userData = ref.read(currentUserProvider);
    if (userData.hasValue && userData.value != null) {
      final userDataMap = userData.value!['data'] as Map<String, dynamic>?;
      _currentUserId = DeliveryDriverIdResolver.fromUserData(userDataMap);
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
    _fcmOnMessageSub?.cancel();
    _fcmOnMessageOpenedSub?.cancel();

    _fcmOnMessageSub = FirebaseMessaging.onMessage.listen((
      RemoteMessage message,
    ) {
      _debug('page FCM onMessage data=${message.data}');
      _handleFcmOrderMessage(message, openAcceptedChat: true);
    });

    _fcmOnMessageOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((
      RemoteMessage message,
    ) {
      _debug('page FCM onMessageOpenedApp data=${message.data}');
      _handleFcmOrderMessage(message);
    });
  }

  void _setupRealtimeOrderEvents() {
    final user = FirebaseAuth.instance.currentUser;
    _debug('setup RTDB authUser=${user?.uid ?? 'null'} anon=${user?.isAnonymous}');
    if (user != null && !user.isAnonymous) {
      _startRealtimeOrderEvents();
      return;
    }

    _firebaseAuthSub?.cancel();
    _firebaseAuthSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      _debug(
        'FirebaseAuth state changed uid=${user?.uid ?? 'null'} anon=${user?.isAnonymous}',
      );
      if (user != null && !user.isAnonymous) {
        _startRealtimeOrderEvents();
      }
    });

    unawaited(_ensureFirebaseAuthForRealtimeEvents());
  }

  Future<void> _ensureFirebaseAuthForRealtimeEvents() async {
    try {
      _debug('signing in with backend custom token for RTDB');
      final ok = await FirebaseAuthService.ensureSignedInForAppUser();
      if (!ok) {
        _debug('Firebase custom-token auth failed');
        _startApiFallback();
        return;
      }
      _startRealtimeOrderEvents();
    } catch (e) {
      _debug('Firebase custom-token auth failed: $e');
      _startApiFallback();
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
      onError: (error) {
        _debug('RTDB onChildAdded error=$error');
        _rtdbLive = false;
        _startApiFallback();
      },
    );
    _orderEventChangedSub = eventsRef.onChildChanged.listen(
      (event) => _handleRealtimeOrderEvent(event, stream: 'onChildChanged'),
      onError: (error) {
        _debug('RTDB onChildChanged error=$error');
        _rtdbLive = false;
        _startApiFallback();
      },
    );

    final srRef = FirebaseDatabase.instanceFor(
      app: Firebase.app(),
      databaseURL: FirebaseDatabaseConfig.databaseUrl,
    ).ref('service_request_open_events');
    _srOpenEventAddedSub = srRef.onChildAdded.listen(
      (event) => _handleRealtimeServiceRequestEvent(event),
      onError: (error) {
        _debug('SR RTDB onChildAdded error=$error');
        _rtdbLive = false;
        _startApiFallback();
      },
    );
    _srOpenEventChangedSub = srRef.onChildChanged.listen(
      (event) => _handleRealtimeServiceRequestEvent(event),
      onError: (error) {
        _debug('SR RTDB onChildChanged error=$error');
        _rtdbLive = false;
        _startApiFallback();
      },
    );
  }

  void _handleRealtimeServiceRequestEvent(DatabaseEvent event) {
    try {
      _markRtdbLive();
      final value = event.snapshot.value;
      if (value is! Map) return;
      final data = Map<dynamic, dynamic>.from(value);
      final updatedAt = _parseRealtimeEventTimestamp(data);
      if (_isOldRealtimeEvent(updatedAt)) return;

      final id = int.tryParse(data['serviceRequestId']?.toString() ?? '') ??
          int.tryParse(event.snapshot.key ?? '');
      final action = data['action']?.toString().toLowerCase().trim();
      if (id == null || action == null) return;

      if (action == 'remove_open') {
        final status = data['status']?.toString().toLowerCase().trim();
        final acceptedBy = int.tryParse(
          data['acceptedByDriverId']?.toString() ?? '',
        );
        final mine = _currentUserId ?? ref.read(currentDeliveryManIdProvider);
        ref.read(openServiceRequestsProvider.notifier).removeById(id);
        if (status == 'accepted' &&
            acceptedBy != null &&
            mine != null &&
            acceptedBy == mine) {
          _openAcceptedServiceChat(id);
        }
        return;
      }
      if (action == 'add_open') {
        unawaited(_reloadOpenServiceRequests());
      }
    } catch (e) {
      _debug('SR RTDB handler exception=$e');
    }
  }

  Future<void> _reloadOpenServiceRequests() async {
    final loc = ref.read(selectedLocationProvider) ??
        ref.read(currentLocationProvider).valueOrNull;
    await ref.read(openServiceRequestsProvider.notifier).load(
          latitude: loc?.latitude,
          longitude: loc?.longitude,
        );
  }

  void _handleRealtimeOrderEvent(
    DatabaseEvent event, {
    required String stream,
  }) {
    try {
      _markRtdbLive();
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
          status == 'cancelled' ||
          action == 'remove_order' ||
          action == 'remove_available_order') {
        _debug('RTDB remove orderId=$orderId status=$status action=$action');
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

  void _openAcceptedServiceChat(int id) {
    if (!mounted || _openedAcceptedServiceChatIds.contains(id)) return;
    _openedAcceptedServiceChatIds.add(id);
    ref.read(openServiceRequestsProvider.notifier).removeById(id);
    unawaited(ref.read(driverServiceRequestsProvider.notifier).load());
    AppRouter.pushPage(
      ServiceRequestChatPage(
        requestId: id,
        isDriver: true,
      ),
    );
  }

  void _handleFcmOrderMessage(
    RemoteMessage message, {
    bool openAcceptedChat = false,
  }) {
    try {
      final data = message.data;
      final type = data['type']?.toString().toLowerCase().trim() ?? '';
      final action = data['action']?.toString().toLowerCase().trim();
      final screen = data['screen']?.toString().toLowerCase().trim();

      if (type == 'new_service_request') {
        unawaited(_reloadOpenServiceRequests());
        return;
      }
      if (type == 'service_request_cancelled' ||
          type == 'service_request_offer_superseded') {
        final id = int.tryParse(data['id']?.toString() ?? '');
        if (id != null) {
          ref.read(openServiceRequestsProvider.notifier).removeById(id);
        }
        return;
      }
      if (type == 'service_request_quote_accepted') {
        final role = data['role']?.toString().toLowerCase().trim() ?? '';
        final id = int.tryParse(data['id']?.toString() ?? '');
        if (id != null &&
            openAcceptedChat &&
            (role.isEmpty || role == 'driver')) {
          _openAcceptedServiceChat(id);
        } else if (id != null) {
          ref.read(openServiceRequestsProvider.notifier).removeById(id);
        }
        return;
      }

      final orderId = _parseNotificationDatabaseOrderId(data);
      _debug(
        'page FCM parsed orderId=$orderId type=$type action=$action screen=$screen data=$data',
      );

      if (!_isDriverOrderNotification(data)) {
        _debug(
          'page FCM ignored non-driver-order notification type=$type action=$action screen=$screen data=$data',
        );
        return;
      }

      if (orderId == null) {
        _debug('page FCM ignored null orderId data=$data');
        return;
      }

      if (type == 'new_order' || action == 'add_order') {
        _debug('page FCM add orderId=$orderId');
        _handleNewOrderNotification(message, orderId);
      } else if (type == 'order_cancelled' ||
          type == 'order_canceled' ||
          action == 'remove_order' ||
          action == 'remove_available_order') {
        _debug('page FCM remove cancelled orderId=$orderId');
        _handleOrderAcceptedByOtherDriver(orderId);
      } else {
        _debug('page FCM ignored orderId=$orderId type=$type action=$action');
      }
    } catch (e) {
      _debug('page FCM handler exception=$e');
    }
  }

  bool _isDriverOrderNotification(Map<String, dynamic> data) {
    final type = data['type']?.toString().toLowerCase().trim();
    final action = data['action']?.toString().toLowerCase().trim();
    final screen = data['screen']?.toString().toLowerCase().trim();

    return type == 'new_order' || action == 'add_order' || screen == 'delivery';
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

  void _handleNewOrderNotification(RemoteMessage message, int orderId) {
    try {
      final data = message.data;
      _debug('handle new order start orderId=$orderId data=$data');

      final databaseOrderId =
          _parseNotificationDatabaseOrderId(data) ?? orderId;
      final orderNumber = _parseNotificationOrderNumber(data, databaseOrderId);
      final pricing = _parseFcmJsonMap(data['pricing']);
      final createdAt = _parseNotificationDate(data['created_at']);
      final notificationOrderJson = _buildNotificationOrderJson(
        data,
        databaseOrderId: databaseOrderId,
        orderNumber: orderNumber,
        pricing: pricing,
      );

      final order = Order.fromJson(
        notificationOrderJson,
      ).copyWith(createdAt: createdAt ?? DateTime.now());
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

  String _resolveImageUrl(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) {
      return '';
    }

    final normalized = rawPath.replaceAll('\\/', '/').trim();
    final fullUrl = ImageHelper.getImageUrl(normalized);
    return Uri.encodeFull(fullUrl);
  }

  void _navigateToTokenExpiredPage([String? customMessage]) {
    if (_hasHandledTokenNavigation || !mounted) return;
    _hasHandledTokenNavigation = true;
    // ignore: discarded_futures
    () async {
      await TokenRefreshService.ensureFreshToken(force: true);
      if (!mounted) return;
      _hasHandledTokenNavigation = false;
      await _loadAvailableOrders();
    }();
  }

  void _handleTokenError(dynamic error) {
    if (ErrorHandlerService.isTokenError(error)) {
      _navigateToTokenExpiredPage();
    }
  }

  Future<void> _loadAvailableOrders() async {
    if (_isLoading) {
      _reloadQueued = true;
      _debug('load available queued because a load is already running');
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
      if (_reloadQueued) {
        _reloadQueued = false;
        await _loadAvailableOrders();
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
    final businesses = _getUniqueBusinesses(order)
        .map((name) => name.trim())
        .where(
          (name) =>
              name.isNotEmpty &&
              name != 'Unknown Store' &&
              name != 'N/A' &&
              name != 'Stores',
        )
        .toList();

    if (businesses.isEmpty) {
      return _trSafe(
        'available_orders_page.multiple_stores',
        fallback: 'Stores',
      );
    }
    return businesses.join(' · ');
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
        ref.read(deliveryHomeStateProvider.notifier).refreshProfile();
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

    ref.read(myOrdersReloadTickProvider.notifier).state++;

    unawaited(_refreshMyOrdersAfterAccept(updatedOrder));

    if (mounted) {
      MessageHandler.showMessage(
        context,
        'available_orders_page.success.order_accepted',
        namedArgs: {'id': order.displayId.toString()},
      );
      DriverClientTrackingFlow.onDeliveryActionAfterFrame(
        context,
        ref: ref,
        orderId: order.id,
        driverId: deliveryManId,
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
    if (statusCode != null && statusCode >= 500) {
      return false;
    }

    if (statusCode == 404 || statusCode == 409) {
      return true;
    }

    final lower = value?.toLowerCase() ?? '';
    if (lower.contains('no_internet') ||
        lower.contains('internet') ||
        lower.contains('timeout') ||
        lower.contains('timed out') ||
        lower.contains('connection') ||
        lower.contains('socket') ||
        lower.contains('server') ||
        lower.contains('accept_failed') ||
        lower.contains('unknown')) {
      return false;
    }

    return lower.contains('already') ||
        lower.contains('taken') ||
        lower.contains('مسبقاً') ||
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

        if (mounted) {
          MessageHandler.showMessage(context, ErrorMapper.handleDioError(e));
        }
        return;
      }
    }

    // Check if it's a string error
    final errorString = e.toString();

    if (_isOrderTakenError(
      errorString,
      statusCode: e is DioException ? e.response?.statusCode : null,
    )) {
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
      padding: EdgeInsets.only(bottom: systemNavInset(context)),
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
                        color: AppColors.primaryDisabled, // Same color for all
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${order.totalPrice.mad} MAD',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary, // Same color for all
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
                  Builder(
                    builder: (_) {
                      final gift = GiftDeliveryInfo.fromPayload(
                        isGift: order.isGift,
                        recipientName: order.recipientName,
                        recipientPhone: order.recipientPhone,
                        locationNotes: order.locationNotes,
                        senderName: order.clientName,
                        recipientAddress: order.address,
                      );
                      if (!gift.isGift) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 8, bottom: 4),
                        child: GiftDeliveryBanner(
                          info: gift,
                          compact: true,
                        ),
                      );
                    },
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
                  ..._buildLocationDetailRows(order),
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
                    Builder(
                      builder: (context) {
                        final promoLines = PromoPriceLines.of(
                          subtotal: order.subtotalPrice,
                          discountAmount: order.discountAmount,
                          promoDiscount: order.promoDiscount,
                          promoScope: order.promoScope,
                          promoStoreName: order.promoStoreName,
                        );
                        return Column(
                          children: [
                    _buildPriceRow(
                      promoLines.discount > 0
                          ? _trSafe(
                              'order_details_page.subtotal_before_discount',
                              fallback: 'Subtotal before discounts',
                            )
                          : _trSafe(
                              'order_details_page.subtotal',
                              fallback: 'Subtotal',
                            ),
                      '${promoLines.subtotal.mad} MAD',
                    ),
                    _buildPriceRow(
                      _trSafe(
                        'order_details_page.delivery_fee',
                        fallback: 'Delivery Fee',
                      ),
                      '${order.deliveryFee.mad} MAD',
                    ),
                    _buildPriceRow(
                      _trSafe(
                        'order_details_page.service_fee',
                        fallback: 'Service Fee',
                      ),
                      '${order.serviceFee.mad} MAD',
                    ),
                    if (promoLines.discount > 0)
                      _buildPriceRow(
                        _trSafe(
                          'order_details_page.discount',
                          fallback: 'Discount',
                        ),
                        '-${promoLines.discount.mad} MAD',
                        valueColor: Colors.green,
                      ),
                    if ((order.promoCode ?? '').trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            promoLines.appliesTo.isEmpty
                                ? order.promoCode!.trim()
                                : '${order.promoCode!.trim()} · ${promoLines.appliesTo}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.green.shade700,
                            ),
                          ),
                        ),
                      ),
                    const Divider(),
                    _buildPriceRow(
                      _trSafe('order_details_page.total', fallback: 'Total'),
                      '${order.totalPrice.mad} MAD',
                      bold: true,
                      valueColor: AppColors.primary,
                    ),
                          ],
                        );
                      },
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

  String? _cleanOrderText(String? value) {
    final cleaned = value?.trim();
    return cleaned == null || cleaned.isEmpty ? null : cleaned;
  }

  List<Widget> _buildLocationDetailRows(Order order) {
    final label = _cleanOrderText(order.locationName);
    final floor = _cleanOrderText(order.floor);
    final building = _cleanOrderText(order.buildingName);
    final gift = GiftDeliveryInfo.fromPayload(
      isGift: order.isGift,
      recipientName: order.recipientName,
      recipientPhone: order.recipientPhone,
      locationNotes: order.locationNotes,
      senderName: order.clientName,
    );
    final notes = _cleanOrderText(gift.addressNotes);

    if (label == null && floor == null && building == null && notes == null) {
      return const <Widget>[];
    }

    return <Widget>[
      const SizedBox(height: 4),
      Text(
        _trSafe(
          'available_orders_page.location_details',
          fallback: 'Location Details',
        ),
        style: const TextStyle(
          fontSize: 14,
          color: Colors.grey,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 8),
      if (label != null)
        _buildDetailRow(
          icon: Icons.label_outline,
          title: _trSafe('address_details.label', fallback: 'Address Label'),
          value: label,
        ),
      if (floor != null)
        _buildDetailRow(
          icon: Icons.stairs_outlined,
          title: _trSafe(
            'address_details.apartment',
            fallback: 'Floor / Apartment',
          ),
          value: floor,
        ),
      if (building != null)
        _buildDetailRow(
          icon: Icons.apartment_outlined,
          title: _trSafe('address_details.building', fallback: 'Building Name'),
          value: building,
        ),
      if (notes != null)
        _buildDetailRow(
          icon: Icons.sticky_note_2_outlined,
          title: _trSafe(
            'available_orders_page.location_notes',
            fallback: 'Location Notes',
          ),
          value: notes,
        ),
    ];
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
                  color: AppColors.primary.withOpacity(0.08),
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
                              color: AppColors.primary,
                            );
                          },
                        )
                      : const Icon(
                          Icons.storefront_rounded,
                          size: 18,
                          color: AppColors.primary,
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
                    '${subtotal.mad} MAD',
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.primary,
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
      if (item.sourceType == 'store_label') continue;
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
                          if (item.isVariablePrice) ...[
                            Text(
                              item.budgetHint.isNotEmpty
                                  ? item.budgetHint
                                  : formatOrderBudgetHint(
                                      isVariablePrice: true,
                                      budgetAmount: item.resolvedBudgetAmount,
                                    ),
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ] else ...[
                            if (item.quantityLabel.isNotEmpty)
                              Text(
                                item.quantityLabel,
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            Text(
                              '${item.unitPrice.mad} MAD',
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 13,
                              ),
                            ),
                            if (hasUnitDiscount)
                              Text(
                                '${item.baseUnitPrice.mad} MAD',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade500,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                          ],
                        ],
                      )
                    else
                      Text(
                        item.quantityLabel.isNotEmpty
                            ? '${item.quantityLabel} • ${_trSafe('available_orders_page.included_in_pack', fallback: 'Included in pack')}'
                            : _trSafe(
                                'available_orders_page.included_in_pack',
                                fallback: 'Included in pack',
                              ),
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
                    '${item.price.mad} MAD',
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
                    '-${item.lineDiscountAmount.mad} MAD',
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
                                        '+${extra.price.mad} MAD',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.green.shade700,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        textAlign: TextAlign.right,
                                      ),
                                      if (hasDiscount)
                                        Text(
                                          '+${baseTotal.mad} MAD',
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
                  '+${_calculateExtrasTotal(item.extras!).mad} MAD',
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
                color: AppColors.primaryDisabled.withOpacity(0.35),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.primaryDisabled),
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
                      color: AppColors.primaryActive,
                    ),
                  ),
                  Text(
                    '${item.subtotal.mad} MAD',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryActive,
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
    final openRequests = ref.watch(openServiceRequestsProvider);
    final visibleOrders = availableOrders.where((order) {
      return order.status != OrderStatus.accepted &&
          !_acceptedOrderIds.contains(order.id) &&
          !_acceptedOrderIds.contains(order.orderNumber);
    }).toList();

    if (!_firstListsReady ||
        (_isLoading && visibleOrders.isEmpty && openRequests.isEmpty)) {
      return const AvailableOrdersLoadingView();
    }
    if (visibleOrders.isEmpty && openRequests.isEmpty) {
      return AvailableOrdersEmptyView(
        title: _trSafe(
          'available_orders_page.no_available_orders',
          fallback: 'No available orders',
        ),
        description: _trSafe(
          'available_orders_page.no_orders_description',
          fallback: 'New delivery orders will appear here when available',
        ),
        refreshLabel: _trSafe(
          'available_orders_page.refresh_orders',
          fallback: 'Refresh Orders',
        ),
        onRefresh: _loadAvailableOrders,
        isLoading: _isLoading,
      );
    }

    return AvailableOrdersListShell(
      controller: _scrollController,
      onRefresh: () async {
        await _handleRefresh();
        final loc = ref.read(selectedLocationProvider) ??
            ref.read(currentLocationProvider).valueOrNull;
        await ref.read(openServiceRequestsProvider.notifier).load(
              latitude: loc?.latitude,
              longitude: loc?.longitude,
            );
      },
      itemCount: visibleOrders.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return const AvailableOpenRequestsSection();
        }
        final order = visibleOrders[index - 1];

        // Check if order is assigned to current user
        final isAssignedToMe =
            _currentUserId != null &&
            order.deliveryDriverId == _currentUserId;

        // Order is "accepted by other" only if:
        // 1. It's in our accepted/removal list, OR
        // 2. Status is accepted AND it's NOT assigned to me
        final isAcceptedByOther =
            _acceptedOrderIds.contains(order.id) ||
            (order.status == OrderStatus.accepted && !isAssignedToMe);

        final isAccepting = _acceptingOrderIds.contains(order.id);

        return _buildOrderCard(
          order,
          isAcceptedByOther,
          isAccepting,
          isAssignedToMe,
        );
      },
    );
  }

  String _areaFromAddress(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '—';
    final parts = trimmed
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    String cleanSegment(String s) {
      var out = s;
      // Remove plus-code fragments like M3W3+R6V or JJXX+HR8.
      out = out.replaceAll(RegExp(r'\b[A-Z0-9]{2,8}\+[A-Z0-9]{2,4}\b', caseSensitive: false), '');
      // Remove coordinate-looking chunks and excessive separators.
      out = out.replaceAll(RegExp(r'^[\.\-_/:\s]+|[\.\-_/:\s]+$'), '');
      out = out.replaceAll(RegExp(r'\s{2,}'), ' ');
      return out.trim();
    }

    final cleaned = parts
        .map(cleanSegment)
        .where((p) => p.isNotEmpty && p != '+')
        .toList();

    if (cleaned.isEmpty) return '—';
    if (cleaned.length == 1) return cleaned.first;
    return cleaned.take(2).join(', ');
  }

  bool _looksLikeGenericPlaceLabel(String? raw) {
    final text = (raw ?? '').trim().toLowerCase();
    if (text.isEmpty) return true;
    const generic = {
      'home',
      'work',
      'house',
      'office',
      'منزل',
      'المنزل',
      'بيت',
      'دار',
      'الدار',
      'عمل',
      'الشغل',
      'العمل',
      'maison',
      'domicile',
      'travail',
      'bureau',
    };
    return generic.contains(text);
  }

  String _resolveDeliveryArea(Order order) {
    final locationName = order.locationName?.trim() ?? '';
    final address = order.address.trim();

    if (locationName.isNotEmpty && !_looksLikeGenericPlaceLabel(locationName)) {
      return _areaFromAddress(locationName);
    }
    if (address.isNotEmpty) {
      return _areaFromAddress(address);
    }
    if (locationName.isNotEmpty) {
      return _areaFromAddress(locationName);
    }
    return '—';
  }

  String _resolveDeliveryPrimaryLabel(Order order) {
    final locationName = (order.locationName ?? '').trim();
    if (locationName.isNotEmpty) {
      return locationName;
    }
    final rawAddress = order.address.trim();
    if (rawAddress.isNotEmpty) return rawAddress;
    return _resolveDeliveryArea(order);
  }

  String? _resolveDeliverySecondaryLine(Order order) {
    final address = order.address.trim();
    final primary = _resolveDeliveryPrimaryLabel(order);
    if (address.isEmpty || address == primary) return null;
    return address;
  }

  double? _distanceKmBetween(
    double? fromLat,
    double? fromLng,
    double? toLat,
    double? toLng,
  ) {
    if (fromLat == null || fromLng == null || toLat == null || toLng == null) {
      return null;
    }
    // Ignore junk coordinates so the card never shows absurd km values.
    final fromLatAbs = fromLat.abs();
    final fromLngAbs = fromLng.abs();
    final toLatAbs = toLat.abs();
    final toLngAbs = toLng.abs();
    if (fromLatAbs < 0.0001 && fromLngAbs < 0.0001) return null;
    if (toLatAbs < 0.0001 && toLngAbs < 0.0001) return null;
    if (fromLat < -90 || fromLat > 90 || toLat < -90 || toLat > 90) return null;
    if (fromLng < -180 || fromLng > 180 || toLng < -180 || toLng > 180) return null;

    final meters = Geolocator.distanceBetween(fromLat, fromLng, toLat, toLng);
    if (meters.isNaN || meters.isInfinite || meters <= 0) return null;
    final km = meters / 1000;
    if (km < 0.05 || km > 80) return null;
    return km;
  }

  double? _nearestPickupDistanceKm(Order order) {
    final loc = ref.read(selectedLocationProvider) ??
        ref.read(currentLocationProvider).valueOrNull;
    if (loc == null) return null;

    double? nearest;
    for (final item in order.items.values) {
      final km = _distanceKmBetween(
        loc.latitude,
        loc.longitude,
        item.businessLatitude,
        item.businessLongitude,
      );
      if (km == null) continue;
      if (nearest == null || km < nearest) nearest = km;
    }
    return nearest;
  }

  double? _estimatedTripDistanceKm(Order order) {
    if (!order.hasCoordinates) return null;

    double? longest;
    for (final item in order.items.values) {
      final km = _distanceKmBetween(
        item.businessLatitude,
        item.businessLongitude,
        order.latitude,
        order.longitude,
      );
      if (km == null) continue;
      if (longest == null || km > longest) longest = km;
    }
    return longest;
  }

  String _ageLabel(DateTime? createdAt) {
    if (createdAt == null) {
      return _trSafe('available_orders_page.just_now', fallback: 'Just now');
    }
    final mins = DateTime.now().difference(createdAt).inMinutes;
    if (mins <= 0) {
      return _trSafe('available_orders_page.just_now', fallback: 'Just now');
    }
    if (mins < 60) {
      return '$mins ${_trSafe('available_orders_page.min_ago', fallback: 'min ago')}';
    }
    final hours = (mins / 60).floor();
    return '$hours ${_trSafe('available_orders_page.hour_ago', fallback: 'h ago')}';
  }

  Widget _metricPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F5F8),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: const Color(0xFF4D5562)),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF4D5562),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderCard(
    Order order,
    bool isAcceptedByOther,
    bool isAccepting,
    bool isAssignedToMe,
  ) {
    final int itemCount =
        order.itemCount > 0 ? order.itemCount : order.topLevelItemCount;
    final feePayout =
        order.deliveryFee + order.serviceFee + order.collectFee;
    final payout = feePayout > 0 ? feePayout : order.totalPrice;
    final pickup = _getBusinessesText(order);
    final deliveryPrimary = _resolveDeliveryPrimaryLabel(order);
    final deliverySecondary = _resolveDeliverySecondaryLine(order);
    final isLikelyNew = order.createdAt != null &&
        DateTime.now().difference(order.createdAt!).inMinutes < 5;
    final pickupKm = _nearestPickupDistanceKm(order);
    final tripKm = _estimatedTripDistanceKm(order);
    final cardBorderColor = isAssignedToMe
        ? const Color(0xFFF5D48D)
        : (isLikelyNew ? const Color(0xFFB7E6C6) : const Color(0xFFEAECEF));

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cardBorderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x12000000),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isAssignedToMe
                    ? const [Color(0xFFFFF8E8), Color(0xFFFFFDF5)]
                    : (isLikelyNew
                        ? const [Color(0xFFEFFAF2), Color(0xFFF9FFFB)]
                        : const [Color(0xFFF7F8FA), Color(0xFFFFFFFF)]),
              ),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    order.displayId,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF4D5562),
                    ),
                  ),
                ),
                if (isLikelyNew)
                  Container(
                    margin: const EdgeInsetsDirectional.only(end: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE7F8ED),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _trSafe(
                        'available_orders_page.new_badge',
                        fallback: 'New',
                      ),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                        color: Color(0xFF1B8A49),
                      ),
                    ),
                  ),
                if (isAssignedToMe)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEFC6),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _trSafe(
                        'available_orders_page.assigned_to_you',
                        fallback: 'Assigned',
                      ),
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF9A6A00),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.storefront_rounded,
                        size: 20, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _trSafe(
                              'available_orders_page.pickup',
                              fallback: 'Pickup',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF7B8492),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            pickup.isNotEmpty ? pickup : '—',
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.place_outlined,
                        size: 20, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _trSafe(
                              'available_orders_page.delivery_area',
                              fallback: 'Delivery area',
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF7B8492),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            deliveryPrimary,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (deliverySecondary != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              deliverySecondary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF8D96A3),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _metricPill(
                            Icons.inventory_2_outlined,
                            '$itemCount ${_trSafe('available_orders_page.items', fallback: 'items')}',
                          ),
                          _metricPill(Icons.schedule, _ageLabel(order.createdAt)),
                          if (pickupKm != null)
                            _metricPill(
                              Icons.near_me_rounded,
                              '${_trSafe('available_orders_page.pickup_distance', fallback: 'Pickup')} ${pickupKm.toStringAsFixed(1)} km',
                            ),
                          if (tripKm != null)
                            _metricPill(
                              Icons.route_rounded,
                              '${_trSafe('available_orders_page.trip_distance', fallback: 'Trip')} ${tripKm.toStringAsFixed(1)} km',
                            ),
                          if (order.hasNotes)
                            _metricPill(
                              Icons.sticky_note_2_outlined,
                              _trSafe('available_orders_page.has_note',
                                  fallback: 'Has note'),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _trSafe(
                            'available_orders_page.your_payout',
                            fallback: 'Your payout',
                          ),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF7B8492),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${payout.mad} MAD',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _trSafe(
                            'available_orders_page.order_total',
                            fallback: 'Order total',
                          ),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF7B8492),
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '${order.totalPrice.mad} MAD',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF2E3440),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _buildOrderButton(
                        order,
                        isAcceptedByOther,
                        isAccepting,
                        isAssignedToMe,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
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
          backgroundColor: AppColors.primary,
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
      return _SwipeToAcceptButton(
        label: _trSafe(
          'available_orders_page.swipe_to_accept',
          fallback: 'Swipe to accept',
        ),
        onAccept: () => _acceptOrder(order),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopApiFallback();
    _firebaseAuthSub?.cancel();
    _orderEventAddedSub?.cancel();
    _orderEventChangedSub?.cancel();
    _srOpenEventAddedSub?.cancel();
    _srOpenEventChangedSub?.cancel();
    _fcmOnMessageSub?.cancel();
    _fcmOnMessageOpenedSub?.cancel();
    _scrollController.dispose();
    _hasHandledTokenNavigation = false;
    super.dispose();
  }
}

/// Swipe thumb fully across to accept — no confirmation popup.
class _SwipeToAcceptButton extends StatefulWidget {
  const _SwipeToAcceptButton({
    required this.label,
    required this.onAccept,
  });

  final String label;
  final Future<void> Function() onAccept;

  @override
  State<_SwipeToAcceptButton> createState() => _SwipeToAcceptButtonState();
}

class _SwipeToAcceptButtonState extends State<_SwipeToAcceptButton> {
  double _progress = 0;
  bool _accepting = false;
  static const double _thumbSize = 52;
  static const double _threshold = 0.88;

  Future<void> _complete() async {
    if (_accepting) return;
    setState(() {
      _accepting = true;
      _progress = 1;
    });
    try {
      await widget.onAccept();
    } finally {
      if (mounted) {
        setState(() {
          _accepting = false;
          _progress = 0;
        });
      }
    }
  }

  void _onDragUpdate(DragUpdateDetails details, double trackWidth) {
    if (_accepting || trackWidth <= 0) return;
    final maxDx = trackWidth - _thumbSize;
    if (maxDx <= 0) return;
    setState(() {
      _progress = (_progress + details.delta.dx / maxDx).clamp(0.0, 1.0);
    });
  }

  void _onDragEnd() {
    if (_accepting) return;
    if (_progress >= _threshold) {
      unawaited(_complete());
    } else {
      setState(() => _progress = 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final maxDx = (width - _thumbSize).clamp(0.0, width);
        final dx = maxDx * _progress;

        return SizedBox(
          height: _thumbSize,
          width: width,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: _thumbSize,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(_thumbSize / 2),
                ),
              ),
              ClipRRect(
                borderRadius: BorderRadius.circular(_thumbSize / 2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    width: dx + _thumbSize / 2,
                    height: _thumbSize,
                    color: AppColors.primary.withValues(alpha: 0.28),
                  ),
                ),
              ),
              Center(
                child: Text(
                  _accepting
                      ? '...'
                      : widget.label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppColors.primary.withValues(alpha: 0.9),
                  ),
                ),
              ),
              Positioned(
                left: dx,
                child: GestureDetector(
                  onHorizontalDragUpdate: (d) => _onDragUpdate(d, width),
                  onHorizontalDragEnd: (_) => _onDragEnd(),
                  child: Container(
                    width: _thumbSize,
                    height: _thumbSize,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: _accepting
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.white,
                            size: 30,
                          ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
