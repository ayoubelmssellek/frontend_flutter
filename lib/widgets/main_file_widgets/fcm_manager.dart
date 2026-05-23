// ignore_for_file: empty_catches

import 'dart:io' show Platform;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/services/notification_navigation_service.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';
import 'package:permission_handler/permission_handler.dart';

// Provider for FCM Manager
final fcmManagerProvider = Provider<FCMManager>((ref) {
  final notificationService = ref.read(notificationServiceProvider);
  return FCMManager(notificationService, ref);
});

bool _isOrderAcceptedRemovalMessage(Map<String, dynamic> data) {
  final type = data['type']?.toString().toLowerCase().trim() ?? '';
  final action = data['action']?.toString().toLowerCase().trim() ?? '';
  return type == 'order_accepted' ||
      type == 'order accepted' ||
      type == 'delivery_order_accepted' ||
      action == 'remove_order' ||
      action == 'remove_available_order' ||
      action == 'order_accepted';
}

int? _parseMessageInt(Map<String, dynamic> data, List<String> keys) {
  for (final key in keys) {
    final value = data[key];
    if (value == null) continue;
    if (value is int) return value;
    final parsed = int.tryParse(value.toString());
    if (parsed != null) return parsed;
  }
  return null;
}

void _fcmDebug(String message) {}

class OrderAcceptedRemovalQueue {
  OrderAcceptedRemovalQueue._();

  static const String _prefsKey = 'pending_order_accepted_removals_v1';

  static Future<void> addFromData(Map<String, dynamic> data) async {
    final orderId = _parseMessageInt(data, const ['order_id', 'orderId', 'id']);
    if (orderId == null) {
      _fcmDebug('queue add ignored null orderId data=$data');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_prefsKey) ?? <String>[];
    final value = orderId.toString();
    if (!ids.contains(value)) {
      ids.add(value);
      await prefs.setStringList(_prefsKey, ids);
      _fcmDebug('queue added orderId=$orderId ids=$ids');
    } else {
      _fcmDebug('queue already has orderId=$orderId ids=$ids');
    }
  }

  static Future<Set<int>> drain() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = prefs.getStringList(_prefsKey) ?? <String>[];
    await prefs.remove(_prefsKey);
    final parsed = ids.map(int.tryParse).whereType<int>().toSet();
    _fcmDebug('queue drained raw=$ids parsed=$parsed');
    return parsed;
  }
}

class FCMManager {
  static bool _listenersRegistered = false;

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final NotificationService _notificationService;
  final Ref _ref;

  FCMManager(this._notificationService, this._ref);

  Future<void> initialize() async {
    try {
      _fcmDebug('initialize start listenersRegistered=$_listenersRegistered');
      // Disable auto notifications - we'll handle them manually
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );

      // Setup message listeners
      if (!_listenersRegistered) {
        _setupMessageListeners();
        _listenersRegistered = true;
      }

      // Request permissions
      await requestPermissions();
      _fcmDebug('initialize done');
    } catch (e, stackTrace) {
      _fcmDebug('initialize exception=$e stack=$stackTrace');
    }
  }

  void _setupMessageListeners() {
    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      try {
        final notification = message.notification;
        final data = message.data;
        _fcmDebug(
          'onMessage id=${message.messageId} sentTime=${message.sentTime} data=$data notificationTitle=${notification?.title} notificationBody=${notification?.body}',
        );
        if (_isOrderAcceptedRemovalMessage(data)) {
          _fcmDebug('onMessage accepted-removal data=$data');
          _applyOrderAcceptedRemoval(data);
          return;
        }
        final extractedImageUrl = _extractImageUrl(message);

        final bool isSilent = data['silent'] == 'true';
        _fcmDebug(
          'onMessage parsed isSilent=$isSilent orderId=${data['order_id'] ?? data['orderId'] ?? data['id'] ?? 'unknown'} title=${notification?.title ?? data['title']} body=${notification?.body ?? data['body']} imageUrl=$extractedImageUrl',
        );

        final String title =
            notification?.title ?? data['title']?.toString() ?? 'New update';
        final String body =
            notification?.body ??
            data['body']?.toString() ??
            'You have a new update';

        if (isSilent) {
          _fcmDebug('onMessage calling showSilentNotification');
          await _notificationService.showSilentNotification(
            title: title,
            body: body,
            orderId:
                data['order_id'] ?? data['orderId'] ?? data['id'] ?? 'unknown',
            data: data,
          );
        } else {
          _fcmDebug('onMessage calling showNotification');
          await _notificationService.showNotification(
            title: title,
            body: body,
            orderId:
                data['order_id'] ?? data['orderId'] ?? data['id'] ?? 'unknown',
            data: data,
            playSound: true,
            imageUrl: extractedImageUrl,
          );
        }
      } catch (e, stackTrace) {
        _fcmDebug('onMessage exception=$e stack=$stackTrace');
      }
    });

    // Handle when app is opened from background via notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      try {
        _fcmDebug(
          'onMessageOpenedApp id=${message.messageId} data=${message.data}',
        );
        if (_isOrderAcceptedRemovalMessage(message.data)) {
          _fcmDebug('onMessageOpenedApp accepted-removal data=${message.data}');
          _applyOrderAcceptedRemoval(message.data);
          return;
        }
        _handleNotificationOpen(message);
      } catch (e, stackTrace) {
        _fcmDebug('onMessageOpenedApp exception=$e stack=$stackTrace');
      }
    });

    // Handle when app is opened from terminated state via notification
    FirebaseMessaging.instance.getInitialMessage().then((
      RemoteMessage? message,
    ) {
      if (message != null) {
        try {
          _fcmDebug(
            'initialMessage id=${message.messageId} data=${message.data}',
          );
          if (_isOrderAcceptedRemovalMessage(message.data)) {
            _fcmDebug('initialMessage accepted-removal data=${message.data}');
            _applyOrderAcceptedRemoval(message.data);
            return;
          }
          _handleNotificationOpen(message);
        } catch (e, stackTrace) {
          _fcmDebug('initialMessage exception=$e stack=$stackTrace');
        }
      }
    });
  }

  void _applyOrderAcceptedRemoval(Map<String, dynamic> data) {
    final orderId = _parseMessageInt(data, const ['order_id', 'orderId', 'id']);
    if (orderId == null) {
      _fcmDebug('apply removal ignored null orderId data=$data');
      return;
    }

    final acceptedByDriverId = _parseMessageInt(data, const [
      'delivery_driver_id',
      'deliveryDriverId',
      'driver_id',
      'driverId',
      'accepted_by_driver_id',
      'acceptedByDriverId',
      'accepted_by',
      'acceptedBy',
    ]);
    final currentDriverId = _ref.read(currentDeliveryManIdProvider);
    final acceptedByCurrentDriver =
        acceptedByDriverId != null &&
        currentDriverId != null &&
        acceptedByDriverId == currentDriverId;
    final availableBefore = _ref.read(availableOrdersProvider);
    final myBefore = _ref.read(myOrdersProvider);
    _fcmDebug(
      'apply removal orderId=$orderId acceptedBy=$acceptedByDriverId currentDriver=$currentDriverId acceptedByCurrent=$acceptedByCurrentDriver availableBefore=${availableBefore.length} ids=${availableBefore.map((o) => o.id).join(',')} myBefore=${myBefore.length}',
    );

    _ref
        .read(availableOrdersProvider.notifier)
        .update(
          (orders) => orders
              .where(
                (order) => order.id != orderId && order.orderNumber != orderId,
              )
              .toList(),
        );
    final availableAfter = _ref.read(availableOrdersProvider);
    _fcmDebug(
      'apply removal availableAfter=${availableAfter.length} removed=${availableBefore.length != availableAfter.length}',
    );

    if (!acceptedByCurrentDriver) {
      _ref
          .read(myOrdersProvider.notifier)
          .update(
            (orders) => orders
                .where(
                  (order) =>
                      order.id != orderId && order.orderNumber != orderId,
                )
                .toList(),
          );
      final myAfter = _ref.read(myOrdersProvider);
      _fcmDebug(
        'apply removal myAfter=${myAfter.length} removed=${myBefore.length != myAfter.length}',
      );
    } else {
      _fcmDebug(
        'apply removal skipped myOrders cleanup because current driver accepted',
      );
    }
  }

  void _handleNotificationOpen(RemoteMessage message) {
    final navigatorKey = AppInitializationService.navigatorKey;
    if (navigatorKey == null) {
      _fcmDebug(
        'notification open ignored navigatorKey=null data=${message.data}',
      );
      return;
    }

    NotificationNavigationService.navigateFromData(
      navigatorKey: navigatorKey,
      data: Map<String, dynamic>.from(message.data),
      maintenanceGuard: (context) =>
          AppInitializationService.blockIfMaintenanceMode(
            context,
            _ref,
            refreshStatus: true,
          ),
    );
  }

  String? _extractImageUrl(RemoteMessage message) {
    final data = message.data;

    final String? fromData =
        data['image']?.toString() ??
        data['image_url']?.toString() ??
        data['imageUrl']?.toString();

    if (fromData != null && fromData.trim().isNotEmpty) {
      return fromData.trim();
    }

    final String? fromAndroid = message.notification?.android?.imageUrl;
    if (fromAndroid != null && fromAndroid.trim().isNotEmpty) {
      return fromAndroid.trim();
    }

    final String? fromApple = message.notification?.apple?.imageUrl;
    if (fromApple != null && fromApple.trim().isNotEmpty) {
      return fromApple.trim();
    }

    return null;
  }

  // Get FCM token
  Future<String?> getToken() async {
    try {
      final token = await _messaging.getToken();
      _fcmDebug(
        'getToken token=${token == null ? 'null' : '${token.substring(0, token.length < 12 ? token.length : 12)}...'}',
      );
      return token;
    } catch (e, stackTrace) {
      _fcmDebug('getToken exception=$e stack=$stackTrace');
      return null;
    }
  }

  // Request notification permissions
  Future<void> requestPermissions() async {
    try {
      if (Platform.isIOS) {
        final settings = await _messaging.getNotificationSettings();
        _fcmDebug('iOS notification status=${settings.authorizationStatus}');
        if (settings.authorizationStatus != AuthorizationStatus.notDetermined) {
          return;
        }

        await _messaging.requestPermission(
          alert: true,
          announcement: false,
          badge: true,
          carPlay: false,
          criticalAlert: false,
          provisional: false,
          sound: true,
        );
      } else if (Platform.isAndroid) {
        // Simple permission request - permission_handler handles Android versions internally
        await Permission.notification.request();
      }
    } catch (e, stackTrace) {
      _fcmDebug('requestPermissions exception=$e stack=$stackTrace');
    }
  }

  // Check if notifications are enabled
  Future<bool> areNotificationsEnabled() async {
    try {
      if (Platform.isIOS) {
        final settings = await _messaging.getNotificationSettings();
        return settings.authorizationStatus == AuthorizationStatus.authorized;
      } else if (Platform.isAndroid) {
        // Simple check - permission_handler handles all Android versions
        final status = await Permission.notification.status;
        return status.isGranted;
      }
      return false;
    } catch (e, stackTrace) {
      _fcmDebug('areNotificationsEnabled exception=$e stack=$stackTrace');
      return false;
    }
  }

  // Optional: Subscribe to topics if needed
  Future<void> subscribeToTopics(String userId, String userRole) async {
    try {
      await _messaging.unsubscribeFromTopic('all_users');
      await _messaging.subscribeToTopic('role_${userRole.toLowerCase()}');
      await _messaging.subscribeToTopic('user_$userId');
    } catch (e, stackTrace) {
      _fcmDebug('subscribeToTopics exception=$e stack=$stackTrace');
    }
  }
}

// Background handler
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();

    final data = message.data;
    _fcmDebug(
      'background message id=${message.messageId} sentTime=${message.sentTime} data=$data notificationTitle=${message.notification?.title} notificationBody=${message.notification?.body}',
    );
    if (_isOrderAcceptedRemovalMessage(data)) {
      _fcmDebug('background accepted-removal data=$data');
      await OrderAcceptedRemovalQueue.addFromData(data);
      return;
    }

    // Data-only messages carry title/body inside the data map.
    final String title = data['title']?.toString() ?? 'Uniqque';
    final String body = data['body']?.toString() ?? '';

    if (title.isEmpty && body.isEmpty) {
      _fcmDebug('background ignored because title/body are empty data=$data');
      return;
    }

    final String orderId =
        data['order_id']?.toString() ??
        data['orderId']?.toString() ??
        data['id']?.toString() ??
        'unknown';

    final imageUrlValue = data['image_url']?.toString();
    final imageValue = data['image']?.toString();
    final String? imageUrl = imageUrlValue?.isNotEmpty == true
        ? imageUrlValue
        : imageValue?.isNotEmpty == true
        ? imageValue
        : null;

    // Show with BigTextStyleInformation so the full body is always visible.
    final service = NotificationService();
    await service.initialize();
    await service.showNotification(
      title: title,
      body: body,
      orderId: orderId,
      data: data,
      imageUrl: imageUrl,
    );
  } catch (e, stackTrace) {
    _fcmDebug('background handler exception=$e stack=$stackTrace');
  }
}
