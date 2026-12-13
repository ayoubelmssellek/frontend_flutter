// ignore_for_file: empty_catches

import 'dart:io' show Platform;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/providers/chat_unread_provider.dart';
import 'package:food_app/services/notification_navigation_service.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';
import 'notification_service.dart';
import 'package:permission_handler/permission_handler.dart';

// Provider for FCM Manager
final fcmManagerProvider = Provider<FCMManager>((ref) {
  final notificationService = ref.read(notificationServiceProvider);
  return FCMManager(notificationService, ref);
});

void _fcmDebug(String message) {}

/// A photo push must not show the stored file path.
String chatNotificationBody(String body) {
  final trimmed = body.trim();
  if (trimmed.isEmpty) return body;
  final looksLikeFile = RegExp(
    r'(service_request_photos/|/storage/|\.(jpe?g|png|webp|gif|heic))(\?|$)',
    caseSensitive: false,
  ).hasMatch(trimmed);
  if (!looksLikeFile) return body;
  return 'صورة';
}

/// iOS FCM is useless until Apple returns an APNs token.
/// The simulator never does; a real iPhone does after permission.
Future<String?> resolveFcmToken() async {
  final messaging = FirebaseMessaging.instance;
  try {
    if (Platform.isIOS) {
      String? apns;
      for (var attempt = 0; attempt < 10; attempt++) {
        apns = await messaging.getAPNSToken();
        if (apns != null && apns.isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      if (apns == null || apns.isEmpty) return null;
    }
    return await messaging.getToken();
  } catch (e, stackTrace) {
    _fcmDebug('resolveFcmToken exception=$e stack=$stackTrace');
    return null;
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

  /// Keep server token in sync when FCM rotates it.
  void listenTokenRefresh(Future<void> Function(String token) onRefresh) {
    _messaging.onTokenRefresh.listen((token) async {
      if (token.trim().isEmpty) return;
      try {
        await onRefresh(token);
      } catch (e, stackTrace) {
        _fcmDebug('onTokenRefresh handler exception=$e stack=$stackTrace');
      }
    });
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
        final extractedImageUrl = _extractImageUrl(message);

        final bool isSilent = data['silent'] == 'true';
        _fcmDebug(
          'onMessage parsed isSilent=$isSilent orderId=${data['order_id'] ?? data['orderId'] ?? data['id'] ?? 'unknown'} title=${notification?.title ?? data['title']} body=${notification?.body ?? data['body']} imageUrl=$extractedImageUrl',
        );

        if (isSilent) {
          _fcmDebug('onMessage ignored silent data message data=$data');
          return;
        }

        // Red dot on Chats tab for chat / service-request activity.
        try {
          final map = <String, dynamic>{};
          data.forEach((k, v) => map['$k'] = v);
          // ignore: unawaited_futures
          _ref.read(chatUnreadProvider.notifier).markFromNotificationData(map);
        } catch (_) {}

        final String title =
            notification?.title ?? data['title']?.toString() ?? '';
        final String body = chatNotificationBody(
          notification?.body ?? data['body']?.toString() ?? '',
        );

        if (title.trim().isEmpty && body.trim().isEmpty) {
          _fcmDebug(
            'onMessage ignored because title/body are empty data=$data',
          );
          return;
        }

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
        _handleNotificationOpen(message);
      } catch (e, stackTrace) {
        _fcmDebug('onMessageOpenedApp exception=$e stack=$stackTrace');
      }
    });

    // The launch message is read once in main(). A second read is empty.
    final launchData = NotificationNavigationService.takeLaunchData();
    if (launchData != null) {
      try {
        _fcmDebug('initialMessage data=$launchData');
        _handleNotificationData(launchData);
      } catch (e, stackTrace) {
        _fcmDebug('initialMessage exception=$e stack=$stackTrace');
      }
    } else {
      FirebaseMessaging.instance.getInitialMessage().then((
        RemoteMessage? message,
      ) async {
        if (message == null) return;
        try {
          final data = Map<String, dynamic>.from(message.data);
          if (!await NotificationNavigationService.claimProcessLaunch(
            'fcm',
            NotificationNavigationService.fcmLaunchStamp(data),
          )) {
            return;
          }
          _handleNotificationOpen(message);
        } catch (e, stackTrace) {
          _fcmDebug('initialMessage exception=$e stack=$stackTrace');
        }
      });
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

    _handleNotificationData(Map<String, dynamic>.from(message.data));
  }

  void _handleNotificationData(Map<String, dynamic> data) {
    final navigatorKey = AppInitializationService.navigatorKey;
    if (navigatorKey == null) {
      _fcmDebug('notification open ignored navigatorKey=null data=$data');
      return;
    }

    NotificationNavigationService.navigateFromData(
      navigatorKey: navigatorKey,
      data: data,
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

  // Get FCM token. On iOS this waits for the APNs token first.
  Future<String?> getToken() => resolveFcmToken();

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

    if (message.notification != null) {
      _fcmDebug(
        'background ignored notification payload because Android/iOS already displays it',
      );
      return;
    }

    // Data-only messages must carry real title/body inside the data map.
    final String title = data['title']?.toString().trim() ?? '';
    final String body = data['body']?.toString().trim() ?? '';
    _fcmDebug(
      'background resolved title="$title" body="$body" rawData=$data notificationTitle=${message.notification?.title} notificationBody=${message.notification?.body}',
    );

    if (title.isEmpty && body.isEmpty) {
      _fcmDebug(
        'background ignored data-only message because title/body are empty data=$data',
      );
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
    _fcmDebug(
      'background calling showNotification orderId=$orderId imageUrl=$imageUrl',
    );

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
