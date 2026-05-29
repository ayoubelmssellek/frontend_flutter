import 'dart:io' show Platform;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:food_app/utils/text_sanitizer.dart';

typedef TrackingStopCallback = Future<void> Function();

/// Android: foreground notification with "Stop tracking".
class TrackingForegroundService {
  TrackingForegroundService._();

  static const MethodChannel _channel = MethodChannel(
    'com.oramadev.uniqque/tracking',
  );
  static const int _iosNotificationId = 8601;
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static bool _handlerInstalled = false;
  static bool _iosNotificationsInitialized = false;
  static TrackingStopCallback? _onStop;

  static void installStopHandler(TrackingStopCallback onStop) {
    _onStop = onStop;
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onStopTracking') {
        await _onStop?.call();
      }
    });
  }

  /// Returns true when the native foreground service was started.
  static Future<bool> start({
    required String title,
    required String text,
    required String stopLabel,
  }) async {
    final cleanTitle = TextSanitizer.stripUnsupportedEmoji(title);
    final cleanText = TextSanitizer.stripUnsupportedEmoji(text);
    final cleanStopLabel = TextSanitizer.stripUnsupportedEmoji(stopLabel);

    if (Platform.isIOS) {
      await _showIosTrackingNotification(title: cleanTitle, text: cleanText);
      return false;
    }
    if (!Platform.isAndroid) return false;
    try {
      await _channel.invokeMethod<void>('startForeground', {
        'title': cleanTitle,
        'text': cleanText,
        'stopLabel': cleanStopLabel,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stop() async {
    if (Platform.isIOS) {
      await _notificationsPlugin.cancel(_iosNotificationId);
      return;
    }
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stopForeground');
    } catch (_) {}
  }

  static Future<bool> consumeStopTrackingRequest() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('consumeStopTrackingRequest') ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> _showIosTrackingNotification({
    required String title,
    required String text,
  }) async {
    await _ensureIosNotificationsInitialized();

    await _notificationsPlugin.show(
      _iosNotificationId,
      title,
      text,
      const NotificationDetails(
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: false,
          threadIdentifier: 'driver_live_tracking',
        ),
      ),
      payload: 'driver_live_tracking',
    );
  }

  static Future<void> _ensureIosNotificationsInitialized() async {
    if (_iosNotificationsInitialized) return;

    const settings = InitializationSettings(
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        defaultPresentAlert: true,
        defaultPresentSound: false,
      ),
    );

    await _notificationsPlugin.initialize(settings);
    _iosNotificationsInitialized = true;
  }
}
