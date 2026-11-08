import 'dart:io' show Platform;

import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:facebook_app_events/facebook_app_events.dart';
import 'package:food_app/config/meta_ads_config.dart';

/// Boots Meta App Events + iOS ATT so install ads can measure opens.
class MetaAdsService {
  MetaAdsService._();

  static final FacebookAppEvents _fb = FacebookAppEvents();
  static bool _started = false;

  static Future<void> initialize() async {
    if (_started) return;
    _started = true;

    if (!MetaAdsConfig.isConfigured) {
      return;
    }

    try {
      var trackingAllowed = true;
      if (Platform.isIOS) {
        final status =
            await AppTrackingTransparency.trackingAuthorizationStatus;
        if (status == TrackingStatus.notDetermined) {
          // Brief delay so the dialog isn’t skipped on cold start.
          await Future<void>.delayed(const Duration(milliseconds: 400));
          await AppTrackingTransparency.requestTrackingAuthorization();
        }
        final after =
            await AppTrackingTransparency.trackingAuthorizationStatus;
        trackingAllowed = after == TrackingStatus.authorized;
      }

      await _fb.setAdvertiserTracking(enabled: trackingAllowed);
      await _fb.setAutoLogAppEventsEnabled(true);
      await _fb.activateApp();
    } catch (_) {}
  }

  static Future<void> logPurchase({
    required double amount,
    String currency = 'MAD',
  }) async {
    if (!MetaAdsConfig.isConfigured) return;
    try {
      await _fb.logPurchase(amount: amount, currency: currency);
    } catch (_) {}
  }

  static Future<void> logCompletedRegistration() async {
    if (!MetaAdsConfig.isConfigured) return;
    try {
      await _fb.logCompletedRegistration();
    } catch (_) {}
  }
}
