// ignore_for_file: empty_catches

import 'dart:io' show Platform, File, Directory;
import 'dart:ui';
import 'dart:math' as math;
import 'dart:typed_data' show ByteData, Uint8List;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:permission_handler/permission_handler.dart';

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

class NotificationService {
  static const String _channelId = 'orders_channel';
  static const String _channelName = 'Order Notifications';
  static const String _channelDescription = 'Channel for order notifications';
  static const String _appName = 'Uniqque';

  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static bool _isInitialized = false;

  void _debug(String message) {}

  // Store notification response callback
  static Function(NotificationResponse)? _onNotificationTapped;

  bool _isOrderAcceptedRemovalData(Map<String, dynamic>? data) {
    final type = data?['type']?.toString();
    final action = data?['action']?.toString();
    return type == 'order_accepted' || action == 'remove_order';
  }

  Future<void> initialize({
    Function(NotificationResponse)? onNotificationTapped,
  }) async {
    if (onNotificationTapped != null) {
      _onNotificationTapped = onNotificationTapped;
    }

    if (_isInitialized) {
      _debug('initialize skipped already initialized');
      return;
    }

    try {
      _debug('initialize start');

      // Android settings
      const AndroidInitializationSettings androidSettings =
          AndroidInitializationSettings('ic_notification');

      // iOS settings - Correct for version 19.5.0
      const DarwinInitializationSettings iosSettings =
          DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
            defaultPresentAlert: true,
            defaultPresentBadge: true,
            defaultPresentSound: true,
          );

      const InitializationSettings initializationSettings =
          InitializationSettings(android: androidSettings, iOS: iosSettings);

      // Initialize with handlers
      await _notificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: _onDidReceiveNotificationResponse,
      );

      // Create simple notification channel with SYSTEM DEFAULT sound
      await _createNotificationChannel();

      _isInitialized = true;
      _debug('initialize done');
    } catch (e, stackTrace) {
      _debug('initialize exception=$e stack=$stackTrace');
    }
  }

  // Notification response handler
  static void _onDidReceiveNotificationResponse(NotificationResponse response) {
    // Handle notification tap here
    _handleNotificationTap(response);

    // Call the external callback if set
    if (_onNotificationTapped != null) {
      _onNotificationTapped!(response);
    }
  }

  static void _handleNotificationTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null) return;
  }

  Future<void> _createNotificationChannel() async {
    try {
      // Simple channel with SYSTEM DEFAULT sound (don't specify custom sound)
      const AndroidNotificationChannel channel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDescription,
        importance: Importance.high,
        playSound: true,
        // DON'T set sound parameter - this will use SYSTEM DEFAULT
        enableVibration: true,
      );

      await _notificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(channel);
    } catch (e, stackTrace) {
      _debug('create channel exception=$e stack=$stackTrace');
    }
  }

  // Show notification with SYSTEM DEFAULT sound
  Future<void> showNotification({
    required String title,
    required String body,
    required String orderId,
    Map<String, dynamic>? data,
    bool playSound = true,
    String? imageUrl,
  }) async {
    try {
      _debug(
        'showNotification start orderId=$orderId title="$title" body="$body" playSound=$playSound imageUrl=$imageUrl data=$data',
      );
      if (_isOrderAcceptedRemovalData(data)) {
        _debug('showNotification skipped accepted-removal data=$data');
        return;
      }

      // Check permission before showing notification (especially for Android 13+)
      final canShowNotification = await _checkAndRequestPermissionIfNeeded();
      _debug('showNotification permission=$canShowNotification');

      if (!canShowNotification) {
        _debug('showNotification skipped no permission');
        return;
      }

      final String normalizedTitle = title.trim().isEmpty
          ? _appName
          : title.trim();
      final String normalizedBody = body.trim().isEmpty
          ? title.trim()
          : body.trim();
      final String? downloadedImagePath = await _downloadImageToFile(imageUrl);
      final bool useBigPictureStyle =
          downloadedImagePath != null && normalizedBody.length <= 110;
      final AndroidBitmap<Object>? largeIcon = downloadedImagePath == null
          ? null
          : FilePathAndroidBitmap(downloadedImagePath);
      final StyleInformation styleInformation = useBigPictureStyle
          ? BigPictureStyleInformation(
              FilePathAndroidBitmap(downloadedImagePath),
              contentTitle: normalizedTitle,
              summaryText: normalizedBody,
              largeIcon: largeIcon,
              hideExpandedLargeIcon: true,
            )
          : BigTextStyleInformation(normalizedBody);

      // Android notification details - USE SYSTEM DEFAULT SOUND
      final AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            icon: 'ic_notification',
            largeIcon: largeIcon,
            importance: Importance.high,
            priority: Priority.high,
            showWhen: true,
            styleInformation: styleInformation,
            playSound: playSound,
            // DON'T set sound parameter - this will use SYSTEM DEFAULT
            enableVibration: true,
            channelShowBadge: true,
            autoCancel: true,
            enableLights: true,
            ledColor: const Color(0xFFFF5722),
            ledOnMs: 1000,
            ledOffMs: 500,
          );

      // iOS notification details - SIMPLIFIED version
      // In version 19.5.0, for default system sound, we can just set presentSound: true
      final DarwinNotificationDetails iosPlatformChannelSpecifics =
          DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: playSound,
            threadIdentifier: 'orders',
            attachments: downloadedImagePath == null
                ? null
                : <DarwinNotificationAttachment>[
                    DarwinNotificationAttachment(downloadedImagePath),
                  ],
            // For default system sound, don't set the 'sound' parameter
            // Only set 'sound' if you have a custom sound file
          );

      final NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
        iOS: iosPlatformChannelSpecifics,
      );

      final int notificationId = DateTime.now().millisecondsSinceEpoch
          .remainder(100000);
      final String payloadJson = json.encode({
        'orderId': orderId,
        'type': 'new_order',
        'timestamp': DateTime.now().toIso8601String(),
        'imageUrl': imageUrl,
        ...?data,
      });

      try {
        await _notificationsPlugin.show(
          notificationId,
          normalizedTitle,
          normalizedBody,
          platformChannelSpecifics,
          payload: payloadJson,
        );
        _debug(
          'showNotification shown id=$notificationId normalizedTitle="$normalizedTitle" normalizedBody="$normalizedBody"',
        );
      } catch (e, stackTrace) {
        _debug(
          'showNotification primary show failed exception=$e stack=$stackTrace, trying fallback',
        );
        // Safety net: guaranteed to work — no largeIcon, no image, no resource lookups.
        const AndroidNotificationDetails androidFallbackSpecifics =
            AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: _channelDescription,
              icon: 'ic_notification',
              importance: Importance.high,
              priority: Priority.high,
              showWhen: true,
              playSound: true,
              enableVibration: true,
              channelShowBadge: true,
              autoCancel: true,
            );

        const NotificationDetails fallbackPlatformDetails = NotificationDetails(
          android: androidFallbackSpecifics,
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        );

        try {
          await _notificationsPlugin.show(
            notificationId,
            normalizedTitle,
            normalizedBody,
            fallbackPlatformDetails,
            payload: payloadJson,
          );
          _debug('showNotification fallback shown id=$notificationId');
        } catch (fallbackError, fallbackStackTrace) {
          _debug(
            'showNotification fallback failed exception=$fallbackError stack=$fallbackStackTrace payload=$payloadJson',
          );
        }
      }
    } catch (e, stackTrace) {
      _debug('showNotification exception=$e stack=$stackTrace data=$data');
    }
  }

  // Show silent notification (no sound)
  Future<void> showSilentNotification({
    required String title,
    required String body,
    required String orderId,
    Map<String, dynamic>? data,
  }) async {
    try {
      _debug(
        'showSilentNotification start orderId=$orderId title="$title" body="$body" data=$data',
      );
      if (_isOrderAcceptedRemovalData(data)) {
        _debug('showSilentNotification skipped accepted-removal data=$data');
        return;
      }

      // Check permission before showing notification
      final canShowNotification = await _checkAndRequestPermissionIfNeeded();
      _debug('showSilentNotification permission=$canShowNotification');

      if (!canShowNotification) {
        _debug('showSilentNotification skipped no permission');
        return;
      }

      const AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            icon: 'ic_notification',
            importance: Importance.high,
            priority: Priority.defaultPriority,
            playSound: false,
            enableVibration: false,
            channelShowBadge: true,
            autoCancel: true,
          );

      const DarwinNotificationDetails iosPlatformChannelSpecifics =
          DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: false,
            presentSound: false,
          );

      const NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
        iOS: iosPlatformChannelSpecifics,
      );

      await _notificationsPlugin.show(
        DateTime.now().millisecondsSinceEpoch.remainder(100000),
        title.trim().isEmpty ? _appName : title.trim(),
        body.trim().isEmpty ? title.trim() : body.trim(),
        platformChannelSpecifics,
        payload: json.encode({
          'orderId': orderId,
          'type': 'silent_update',
          'timestamp': DateTime.now().toIso8601String(),
          ...?data,
        }),
      );
      _debug('showSilentNotification shown orderId=$orderId');
    } catch (e, stackTrace) {
      _debug(
        'showSilentNotification exception=$e stack=$stackTrace data=$data',
      );
    }
  }

  // Check and request permission if needed
  Future<bool> _checkAndRequestPermissionIfNeeded() async {
    try {
      if (Platform.isAndroid) {
        // For Android, check notification permission
        final status = await Permission.notification.status;
        _debug('permission android status=$status');

        if (status.isDenied) {
          // Request permission
          final newStatus = await Permission.notification.request();
          _debug('permission android requested status=$newStatus');

          return newStatus.isGranted;
        } else if (status.isPermanentlyDenied) {
          return false;
        } else if (status.isGranted) {
          return true;
        }
      } else if (Platform.isIOS) {
        final settings = await FirebaseMessaging.instance
            .getNotificationSettings();
        _debug('permission ios status=${settings.authorizationStatus}');
        return settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
      }

      return false;
    } catch (e, stackTrace) {
      _debug('permission check exception=$e stack=$stackTrace');
      return false;
    }
  }

  // Request Android notification permission (for Android 13+)
  Future<void> requestAndroidNotificationPermission() async {
    try {
      if (Platform.isAndroid) {
        final status = await Permission.notification.status;

        if (status.isDenied) {
          final newStatus = await Permission.notification.request();

          if (newStatus.isGranted) {
          } else if (newStatus.isPermanentlyDenied) {}
        } else if (status.isGranted) {
        } else if (status.isPermanentlyDenied) {}
      }
    } catch (e, stackTrace) {
      _debug(
        'requestAndroidNotificationPermission exception=$e stack=$stackTrace',
      );
    }
  }

  // Check if notifications are enabled
  Future<bool> areNotificationsEnabled() async {
    try {
      if (Platform.isAndroid) {
        final status = await Permission.notification.status;
        return status.isGranted;
      } else if (Platform.isIOS) {
        final settings = await FirebaseMessaging.instance
            .getNotificationSettings();
        return settings.authorizationStatus == AuthorizationStatus.authorized ||
            settings.authorizationStatus == AuthorizationStatus.provisional;
      }
      return false;
    } catch (e, stackTrace) {
      _debug('areNotificationsEnabled exception=$e stack=$stackTrace');
      return false;
    }
  }

  String _buildBody(String title, String body) {
    final trimmedTitle = title.trim();
    final trimmedBody = body.trim();

    if (trimmedTitle.isEmpty) {
      return trimmedBody;
    }
    if (trimmedBody.isEmpty) {
      return trimmedTitle;
    }
    return '$trimmedTitle\n$trimmedBody';
  }

  Future<String?> _downloadImageToFile(String? imageUrl) async {
    try {
      if (imageUrl == null || imageUrl.trim().isEmpty) {
        return null;
      }

      final uri = Uri.tryParse(imageUrl.trim());
      if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
        return null;
      }

      _debug('download image start url=$imageUrl');
      final response = await http.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        _debug(
          'download image failed status=${response.statusCode} url=$imageUrl',
        );
        return null;
      }

      if (response.bodyBytes.isEmpty) {
        _debug('download image failed empty body url=$imageUrl');
        return null;
      }

      final String extension = _detectImageExtension(uri.path);
      final String filePath =
          '${Directory.systemTemp.path}${Platform.pathSeparator}notif_${DateTime.now().millisecondsSinceEpoch}.$extension';

      final file = File(filePath);
      await file.writeAsBytes(response.bodyBytes, flush: true);
      _debug('download image saved path=${file.path}');
      return file.path;
    } catch (e, stackTrace) {
      _debug('download image exception=$e stack=$stackTrace url=$imageUrl');
      return null;
    }
  }

  Future<String?> _createRoundedFallbackIconFromAsset() async {
    try {
      final ByteData data = await rootBundle.load('assets/icon/icon.png');
      final bytes = data.buffer.asUint8List();
      return await _createRoundedImageFromBytes(bytes, 'notif_fallback');
    } catch (e, stackTrace) {
      _debug('create fallback icon exception=$e stack=$stackTrace');
      return null;
    }
  }

  Future<String?> _createRoundedImageFromFile(String imagePath) async {
    try {
      final bytes = await File(imagePath).readAsBytes();
      return await _createRoundedImageFromBytes(bytes, 'notif_round');
    } catch (e, stackTrace) {
      _debug('create rounded image from file exception=$e stack=$stackTrace');
      return null;
    }
  }

  Future<String?> _createRoundedImageFromBytes(
    Uint8List sourceBytes,
    String namePrefix,
  ) async {
    try {
      final codec = await instantiateImageCodec(sourceBytes);
      final frame = await codec.getNextFrame();
      final sourceImage = frame.image;

      final int side = math.min(sourceImage.width, sourceImage.height);
      if (side <= 0) return null;

      final recorder = PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()
        ..isAntiAlias = true
        ..filterQuality = FilterQuality.high;

      final srcLeft = (sourceImage.width - side) / 2.0;
      final srcTop = (sourceImage.height - side) / 2.0;
      final srcRect = Rect.fromLTWH(
        srcLeft,
        srcTop,
        side.toDouble(),
        side.toDouble(),
      );
      final dstRect = Rect.fromLTWH(0, 0, side.toDouble(), side.toDouble());

      canvas.save();
      canvas.clipPath(Path()..addOval(dstRect));
      canvas.drawImageRect(sourceImage, srcRect, dstRect, paint);
      canvas.restore();

      final roundedImage = await recorder.endRecording().toImage(side, side);
      final byteData = await roundedImage.toByteData(
        format: ImageByteFormat.png,
      );
      if (byteData == null) return null;

      final filePath =
          '${Directory.systemTemp.path}${Platform.pathSeparator}${namePrefix}_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(filePath);
      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      return file.path;
    } catch (e, stackTrace) {
      _debug('create rounded image exception=$e stack=$stackTrace');
      return null;
    }
  }

  String _detectImageExtension(String path) {
    final lowerPath = path.toLowerCase();
    if (lowerPath.endsWith('.png')) return 'png';
    if (lowerPath.endsWith('.webp')) return 'webp';
    if (lowerPath.endsWith('.gif')) return 'gif';
    return 'jpg';
  }

  // Clear all notifications
  Future<void> clearAllNotifications() async {
    try {
      await _notificationsPlugin.cancelAll();
    } catch (e, stackTrace) {
      _debug('clearAllNotifications exception=$e stack=$stackTrace');
    }
  }

  // iOS specific: Request notification permissions
  Future<void> requestIOSPermissions() async {
    try {
      final iOSPlugin = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();

      if (iOSPlugin != null) {
        final bool? result = await iOSPlugin.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        _debug('requestIOSPermissions result=$result');
      }
    } catch (e, stackTrace) {
      _debug('requestIOSPermissions exception=$e stack=$stackTrace');
    }
  }

  // Check Android notification permission status
  Future<bool?> checkAndroidNotificationPermission() async {
    try {
      if (Platform.isAndroid) {
        final androidPlugin = _notificationsPlugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();

        if (androidPlugin != null) {
          final granted = await androidPlugin.areNotificationsEnabled();
          return granted;
        }
      }
      return null;
    } catch (e, stackTrace) {
      _debug(
        'checkAndroidNotificationPermission exception=$e stack=$stackTrace',
      );
      return null;
    }
  }

  // Get notification permission status for iOS
  Future<void> checkIOSNotificationSettings() async {
    try {
      // In version 19.5.0, we need to use requestPermissions to check status
      await requestIOSPermissions();
    } catch (e, stackTrace) {
      _debug('checkIOSNotificationSettings exception=$e stack=$stackTrace');
    }
  }

  // Register notification tapped callback
  void setOnNotificationTapped(Function(NotificationResponse) callback) {
    _onNotificationTapped = callback;
  }
}
