import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/services.dart';
import 'package:food_app/utils/text_sanitizer.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef TrackingStopCallback = Future<void> Function();

/// Android: foreground notification with "Stop tracking".
class TrackingForegroundService {
  TrackingForegroundService._();

  static const MethodChannel _channel = MethodChannel(
    'com.oramadev.uniqque/tracking',
  );
  static const int _iosNotificationId = 8601;
  static const String _iosCategoryId = 'driver_live_tracking';
  static const String _iosStopActionId = 'stop_driver_live_tracking';
  static const String _iosPendingStopKey =
      'driver_live_tracking_ios_stop_requested';
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static bool _handlerInstalled = false;
  static bool _iosNotificationsInitialized = false;
  static TrackingStopCallback? _onStop;

  static List<DarwinNotificationCategory> iosNotificationCategories(
    String stopLabel,
  ) {
    return [
      DarwinNotificationCategory(
        _iosCategoryId,
        actions: [
          DarwinNotificationAction.plain(
            _iosStopActionId,
            stopLabel,
            options: {
              DarwinNotificationActionOption.foreground,
              DarwinNotificationActionOption.destructive,
            },
          ),
        ],
      ),
    ];
  }

  static Future<bool> handleNotificationResponse(
    NotificationResponse response,
  ) async {
    if (response.actionId != _iosStopActionId) return false;
    await _markIosStopRequested();
    await _onStop?.call();
    return true;
  }

  static void installStopHandler(TrackingStopCallback onStop) {
    _onStop = onStop;
    if (Platform.isIOS) {
      unawaited(_ensureIosNotificationsInitialized('Stop tracking'));
      unawaited(_consumePendingIosStopResponse());
    }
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
      await _showIosTrackingNotification(
        title: cleanTitle,
        text: cleanText,
        stopLabel: cleanStopLabel,
      );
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

  static Future<bool> isRunning() async {
    if (!Platform.isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isForegroundRunning') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> consumeStopTrackingRequest() async {
    if (Platform.isIOS) {
      final prefs = await SharedPreferences.getInstance();
      final requested = prefs.getBool(_iosPendingStopKey) ?? false;
      if (requested) {
        await prefs.remove(_iosPendingStopKey);
      }
      return requested;
    }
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
    required String stopLabel,
  }) async {
    await _ensureIosNotificationsInitialized(stopLabel);

    await _notificationsPlugin.show(
      _iosNotificationId,
      title,
      text,
      const NotificationDetails(
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: false,
          threadIdentifier: _iosCategoryId,
          categoryIdentifier: _iosCategoryId,
        ),
      ),
      payload: _iosCategoryId,
    );
  }

  static Future<void> _ensureIosNotificationsInitialized(
    String stopLabel,
  ) async {
    if (_iosNotificationsInitialized) return;

    final settings = InitializationSettings(
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        defaultPresentAlert: true,
        defaultPresentSound: false,
        notificationCategories: iosNotificationCategories(stopLabel),
      ),
    );

    await _notificationsPlugin.initialize(
      settings,
      onDidReceiveNotificationResponse: handleNotificationResponse,
    );
    _iosNotificationsInitialized = true;
  }

  static Future<void> _markIosStopRequested() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_iosPendingStopKey, true);
  }

  static Future<void> _consumePendingIosStopResponse() async {
    if (!await consumeStopTrackingRequest()) return;
    await _onStop?.call();
  }
}
