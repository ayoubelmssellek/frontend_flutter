// ignore_for_file: empty_catches

import 'dart:io' show Platform;
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'notification_service.dart';
import 'package:permission_handler/permission_handler.dart';

// Provider for FCM Manager
final fcmManagerProvider = Provider<FCMManager>((ref) {
  final notificationService = ref.read(notificationServiceProvider);
  return FCMManager(notificationService);
});

class FCMManager {
  static bool _listenersRegistered = false;

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final NotificationService _notificationService;
  
  FCMManager(this._notificationService);

  Future<void> initialize() async {
    try {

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

    } catch (e) {
    }
  }

  void _setupMessageListeners() {
    // Handle foreground messages
    FirebaseMessaging.onMessage.listen((RemoteMessage message) async {
      final notification = message.notification;
      final data = message.data;
      final extractedImageUrl = _extractImageUrl(message);

      debugPrint(
        '[FCM] onMessage id=${message.messageId} '
        'title=${notification?.title ?? data['title']} '
        'body=${notification?.body ?? data['body']} '
        'data=$data '
        'androidImage=${message.notification?.android?.imageUrl} '
        'appleImage=${message.notification?.apple?.imageUrl} '
        'extractedImage=$extractedImageUrl',
      );

      final bool isSilent = data['silent'] == 'true';

      final String title =
          notification?.title ?? data['title']?.toString() ?? 'New update';
      final String body =
          notification?.body ?? data['body']?.toString() ?? 'You have a new update';

      if (isSilent) {
        await _notificationService.showSilentNotification(
          title: title,
          body: body,
          orderId: data['order_id'] ?? data['orderId'] ?? data['id'] ?? 'unknown',
          data: data,
        );
      } else {
        await _notificationService.showNotification(
          title: title,
          body: body,
          orderId: data['order_id'] ?? data['orderId'] ?? data['id'] ?? 'unknown',
          data: data,
          playSound: true,
          imageUrl: extractedImageUrl,
        );
      }
    });

    // Handle when app is opened from background via notification
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      _handleNotificationOpen(message);
    });

    // Handle when app is opened from terminated state via notification
    FirebaseMessaging.instance.getInitialMessage().then((RemoteMessage? message) {
      if (message != null) {
        _handleNotificationOpen(message);
      }
    });
  }

  void _handleNotificationOpen(RemoteMessage message) {
    final data = message.data;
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
      return await _messaging.getToken();
    } catch (e) {
      return null;
    }
  }

  // Request notification permissions
  Future<void> requestPermissions() async {
    try {
      if (Platform.isIOS) {
        
        final settings = await _messaging.requestPermission(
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
        final status = await Permission.notification.request();
      }
    } catch (e) {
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
    } catch (e) {
      return false;
    }
  }

  // Optional: Subscribe to topics if needed
  Future<void> subscribeToTopics(String userId, String userRole) async {
    try {
      await _messaging.unsubscribeFromTopic('all_users');
      await _messaging.subscribeToTopic('role_${userRole.toLowerCase()}');
      await _messaging.subscribeToTopic('user_$userId');
      
    } catch (e) {
    }
  }
}

// Background handler
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();

  final data = message.data;

  // Data-only messages carry title/body inside the data map.
  final String title = data['title']?.toString() ?? 'Uniqque';
  final String body  = data['body']?.toString()  ?? '';

  if (title.isEmpty && body.isEmpty) return;

  final String orderId = data['order_id']?.toString()
      ?? data['orderId']?.toString()
      ?? data['id']?.toString()
      ?? 'unknown';

  final String? imageUrl = (data['image_url']?.toString()?.isNotEmpty ?? false)
      ? data['image_url']!.toString()
      : (data['image']?.toString()?.isNotEmpty ?? false)
          ? data['image']!.toString()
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
}