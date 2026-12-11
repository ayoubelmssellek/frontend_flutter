import 'dart:io';

import 'package:flutter/services.dart';

class GoogleMapsConfig {
  static const MethodChannel _channel =
      MethodChannel('com.oramadev.uniqque/maps_key');

  static String _apiKey = '';
  static Map<String, String> _headers = const {};

  /// The map key for this phone. Android reads the manifest key.
  /// iPhone reads `GMSApiKey`. Search, the road line, snap-to-road,
  /// and addresses use this same key.
  static String get apiKey {
    if (_apiKey.isEmpty) {
      throw Exception('Google Maps API key not configured');
    }
    return _apiKey;
  }

  static Map<String, String> get httpHeaders => _headers;

  static const double defaultZoom = 16.0;
  static const double minZoom = 10.0;
  static const double maxZoom = 20.0;

  static const int locationUpdateDistanceFilter = 50;
  static const int locationCacheExpiryMinutes = 30;

  static bool get isConfigured => _apiKey.isNotEmpty;

  static Future<void> load() async {
    try {
      final raw = await _channel.invokeMapMethod<String, String>('identity');
      final key = (raw?['key'] ?? '').trim();
      _apiKey = key;
      if (Platform.isAndroid) {
        final packageName = (raw?['package'] ?? '').trim();
        final cert = (raw?['cert'] ?? '').trim();
        _headers = {
          if (packageName.isNotEmpty) 'X-Android-Package': packageName,
          if (cert.isNotEmpty) 'X-Android-Cert': cert,
        };
      } else if (Platform.isIOS) {
        final bundle = (raw?['bundle'] ?? '').trim();
        _headers = {
          if (bundle.isNotEmpty) 'X-Ios-Bundle-Identifier': bundle,
        };
      } else {
        _headers = const {};
      }
    } catch (_) {
      _apiKey = '';
      _headers = const {};
    }
  }
}
