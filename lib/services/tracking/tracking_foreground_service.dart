import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

typedef TrackingStopCallback = Future<void> Function();

/// Android: foreground notification with "Stop tracking".
class TrackingForegroundService {
  TrackingForegroundService._();

  static const MethodChannel _channel = MethodChannel(
    'com.oramadev.uniqque/tracking',
  );

  static bool _handlerInstalled = false;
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
    if (!Platform.isAndroid) return false;
    try {
      await _channel.invokeMethod<void>('startForeground', {
        'title': title,
        'text': text,
        'stopLabel': stopLabel,
      });
      return true;
    } on PlatformException catch (e, st) {
      debugPrint('[TrackingForegroundService] start failed: $e\n$st');
      return false;
    } catch (e, st) {
      debugPrint('[TrackingForegroundService] start failed: $e\n$st');
      return false;
    }
  }

  static Future<void> stop() async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('stopForeground');
    } catch (e, st) {
      debugPrint('[TrackingForegroundService] stop failed: $e\n$st');
    }
  }
}
