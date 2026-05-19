import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:easy_localization/easy_localization.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';
import 'dart:io';

// Colors
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyText = Color(0xFF666666);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

enum LocationPermissionResult {
  granted,
  denied,
  permanentlyDenied,
  serviceDisabled,
}

class LocationPermissionHandler {
  static final LocationPermissionHandler _instance = LocationPermissionHandler._internal();
  factory LocationPermissionHandler() => _instance;
  LocationPermissionHandler._internal();

  /// Driver-only: user tapped "I agree" on the prominent background disclosure.
  static const String _backgroundDisclosureKey =
      'driver_background_location_disclosure_accepted';

  int _denialCount = 0;

  /// Get current denial count (for checking outside)
  int get denialCount => _denialCount;

  /// Driver-only: live map + order tracking (background location).
  /// Prominent disclosure is shown once after the driver agrees; not shown to clients.
  Future<LocationPermissionResult> requestDriverTrackingLocationAccess(
    BuildContext context,
  ) async {
    if (!context.mounted) return LocationPermissionResult.denied;

    final gpsReady = await _ensureLocationServiceEnabled(context);
    if (!gpsReady) {
      return LocationPermissionResult.serviceDisabled;
    }

    if (!context.mounted) return LocationPermissionResult.denied;

    var permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.deniedForever) {
      await _showDriverBackgroundDeniedDialog(context);
      return LocationPermissionResult.permanentlyDenied;
    }

    // Driver disclosure is separate from client/guest location — show even if
    // while-in-use was already granted on the client home screen.
    final disclosureAccepted = await ensureDriverBackgroundDisclosureAccepted(
      context,
    );
    if (!disclosureAccepted) {
      return LocationPermissionResult.denied;
    }

    if (!context.mounted) return LocationPermissionResult.denied;

    permission = await Geolocator.checkPermission();

    if (permission == LocationPermission.denied) {
      if (_denialCount >= 3) {
        await _showRepeatedDenialDialog(context, forBackground: true);
        return LocationPermissionResult.permanentlyDenied;
      }

      permission = await Geolocator.requestPermission();

      if (permission == LocationPermission.denied) {
        _denialCount++;
        if (_denialCount >= 3) {
          await _showRepeatedDenialDialog(context, forBackground: true);
          return LocationPermissionResult.permanentlyDenied;
        }
        if (context.mounted) {
          await _showPermissionDeniedDialog(context);
        }
        return LocationPermissionResult.denied;
      }

      if (permission == LocationPermission.deniedForever) {
        if (context.mounted) {
          await _showDriverBackgroundDeniedDialog(context);
        }
        return LocationPermissionResult.permanentlyDenied;
      }
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.whileInUse) {
      await _requestBackgroundLocationPermission();
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse) {
      _denialCount = 0;
      return LocationPermissionResult.granted;
    }

    if (permission == LocationPermission.deniedForever) {
      if (context.mounted) {
        await _showDriverBackgroundDeniedDialog(context);
      }
      return LocationPermissionResult.permanentlyDenied;
    }

    return LocationPermissionResult.denied;
  }

  /// Used by tracking when no [BuildContext] is available.
  Future<bool> ensureDriverTrackingLocationAccess() async {
    final context = AppInitializationService.navigatorKey?.currentContext;
    if (context != null && context.mounted) {
      final result = await requestDriverTrackingLocationAccess(context);
      return result == LocationPermissionResult.granted;
    }

    // Without UI we cannot show disclosure; never start tracking if not consented.
    if (!await hasDriverBackgroundDisclosureAccepted()) {
      return false;
    }

    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  /// Client / general: while-in-use only (address, nearby stores). No background disclosure.
  Future<LocationPermissionResult> requestLocationAccess(BuildContext context) async {
    final gpsReady = await _ensureLocationServiceEnabled(context);
    if (!gpsReady) {
      return LocationPermissionResult.serviceDisabled;
    }

    // Step 2: Check current permission status
    LocationPermission permission = await Geolocator.checkPermission();

    // If permanently denied, guide to settings
    if (permission == LocationPermission.deniedForever) {
      await _showPermanentlyDeniedDialog(context);
      return LocationPermissionResult.permanentlyDenied;
    }

    // If denied, request permission
    if (permission == LocationPermission.denied) {
      // ✅ If denied 3+ times, show manual settings dialog instead
      if (_denialCount >= 3) {
        await _showRepeatedDenialDialog(context);
        return LocationPermissionResult.permanentlyDenied;
      }

      // Request while-in-use only — never background (drivers use [requestDriverTrackingLocationAccess]).
      permission = await Geolocator.requestPermission();

      // If user denied this time
      if (permission == LocationPermission.denied) {
        _denialCount++;
        
        // If just reached 3 denials, show manual settings dialog
        if (_denialCount >= 3) {
          await _showRepeatedDenialDialog(context);
          return LocationPermissionResult.permanentlyDenied;
        }
        
        // Otherwise show simple denial message
        await _showPermissionDeniedDialog(context);
        return LocationPermissionResult.denied;
      }

      // If permanently denied by system
      if (permission == LocationPermission.deniedForever) {
        await _showPermanentlyDeniedDialog(context);
        return LocationPermissionResult.permanentlyDenied;
      }
    }

    // Success!
    _denialCount = 0; // Reset counter on success
    return LocationPermissionResult.granted;
  }

  /// Waits until GPS is on or the user cancels. Avoids re-showing the dialog after
  /// returning from system settings when location is already enabled.
  Future<bool> _ensureLocationServiceEnabled(BuildContext context) async {
    if (await Geolocator.isLocationServiceEnabled()) {
      return true;
    }

    while (true) {
      if (!context.mounted) return false;
      if (await Geolocator.isLocationServiceEnabled()) {
        return true;
      }

      final openSettings = await _showGPSDisabledDialog(context);
      if (openSettings != true) {
        return false;
      }

      await Geolocator.openLocationSettings();

      final enabled = await _waitForLocationServiceEnabled(
        timeout: const Duration(minutes: 2),
      );
      if (enabled) {
        return true;
      }
    }
  }

  Future<bool> _waitForLocationServiceEnabled({
    required Duration timeout,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (await Geolocator.isLocationServiceEnabled()) {
        return true;
      }
      await Future.delayed(const Duration(milliseconds: 400));
    }
    return Geolocator.isLocationServiceEnabled();
  }

  /// Dialog: GPS is disabled
  Future<bool> _showGPSDisabledDialog(BuildContext context) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.location_off, color: Colors.orange, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _tr('location_permission.gps_disabled', 'GPS غير مفعّل'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr(
                'location_permission.gps_disabled_message',
                'لتحديد موقعك، يجب تفعيل GPS من إعدادات الجهاز',
              ),
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      Platform.isIOS
                          ? _tr('location_permission.ios_gps_hint', 'الإعدادات > الخصوصية > خدمات الموقع')
                          : _tr('location_permission.android_gps_hint', 'الإعدادات > الموقع > تشغيل'),
                      style: TextStyle(fontSize: 12, color: Colors.blue.shade700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_tr('common.cancel', 'إلغاء')),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.settings, size: 18),
            label: Text(_tr('location_permission.open_settings', 'فتح الإعدادات')),
            style: ElevatedButton.styleFrom(
              backgroundColor: secondaryRed,
              foregroundColor: white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  /// Dialog: Permission denied once or twice (simple message)
  Future<void> _showPermissionDeniedDialog(BuildContext context) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.location_off, color: Colors.orange, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                _tr('location_permission.permission_denied', 'تم رفض الإذن'),
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Text(
          _tr(
            'location_permission.permission_denied_message',
            'نحتاج إلى إذن الوصول لموقعك لنتمكن من توصيل طلباتك',
          ),
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.ok', 'حسناً')),
          ),
        ],
      ),
    );
  }

  /// Driver-only prominent disclosure (once). Returns false if user taps "Not now".
  Future<bool> ensureDriverBackgroundDisclosureAccepted(
    BuildContext context,
  ) async {
    if (await hasDriverBackgroundDisclosureAccepted()) {
      return true;
    }
    if (!context.mounted) return false;
    final consented = await _showBackgroundLocationDisclosureDialog(context);
    if (!consented) {
      return false;
    }
    await _setBackgroundDisclosureAccepted();
    return true;
  }

  Future<bool> hasDriverBackgroundDisclosureAccepted() async {
    return _hasBackgroundDisclosureAccepted();
  }

  Future<bool> _hasBackgroundDisclosureAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_backgroundDisclosureKey) ?? false;
  }

  Future<void> _setBackgroundDisclosureAccepted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_backgroundDisclosureKey, true);
  }

  Future<bool> _requestBackgroundLocationPermission() async {
    if (Platform.isIOS) {
      final status = await ph.Permission.locationAlways.status;
      if (status.isGranted) return true;
      final result = await ph.Permission.locationAlways.request();
      return result.isGranted;
    }

    if (!Platform.isAndroid) return true;

    final alwaysStatus = await ph.Permission.locationAlways.status;
    if (alwaysStatus.isGranted) return true;

    final whenInUseStatus = await ph.Permission.locationWhenInUse.status;
    if (!whenInUseStatus.isGranted) return false;

    final result = await ph.Permission.locationAlways.request();
    return result.isGranted;
  }

  Future<bool> _showBackgroundLocationDisclosureDialog(
    BuildContext context,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          _tr(
            'location_permission.background_title',
            'Location while you deliver',
          ),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: Text(
          _tr(
            'location_permission.background_body',
            'When you accept an order, Uniqque needs background location to send your live position to the customer\'s tracking map and to update your delivery route on the map while you drive—even if you switch apps or lock your phone. Tracking stops when you mark the order delivered.',
          ),
          style: const TextStyle(fontSize: 15, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_tr('location_permission.decline', 'Not now')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: secondaryRed,
              foregroundColor: white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(_tr('location_permission.background_agree', 'I agree')),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  Future<void> _showBackgroundPermissionRequiredDialog(
    BuildContext context,
  ) async {
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          _tr(
            'location_permission.background_required_title',
            'Background location required',
          ),
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr(
                'location_permission.background_required_message',
                'To keep the customer\'s live map and your delivery route updated while you drive, allow location "All the time" in app settings.',
              ),
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
            const SizedBox(height: 16),
            _buildSettingsInstructions(forBackground: true),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.later', 'Later')),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.pop(context);
              await ph.openAppSettings();
            },
            icon: const Icon(Icons.settings_applications, size: 18),
            label: Text(_tr('location_permission.open_app_settings', 'Open settings')),
            style: ElevatedButton.styleFrom(
              backgroundColor: secondaryRed,
              foregroundColor: white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showDriverBackgroundDeniedDialog(BuildContext context) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          _tr('location_permission.manual_enable', 'Manual enable required'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr(
                'location_permission.background_permanently_denied_message',
                'Location is blocked. Allow "All the time" in app settings so customers can see you on the map during deliveries.',
              ),
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 16),
            _buildSettingsInstructions(forBackground: true),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.cancel', 'Cancel')),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.pop(context);
              await ph.openAppSettings();
            },
            icon: const Icon(Icons.settings_applications, size: 18),
            label: Text(_tr('location_permission.open_app_settings', 'Open settings')),
            style: ElevatedButton.styleFrom(
              backgroundColor: secondaryRed,
              foregroundColor: white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Dialog: Permission denied 3+ times (with manual settings guide)
  Future<void> _showRepeatedDenialDialog(
    BuildContext context, {
    bool forBackground = false,
  }) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: secondaryRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.block, color: secondaryRed, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _tr('location_permission.access_required', 'الوصول مطلوب'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr(
                'location_permission.repeated_denial_message',
                'لقد رفضت الإذن عدة مرات. يرجى السماح يدوياً من إعدادات التطبيق',
              ),
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 16),
            _buildSettingsInstructions(forBackground: forBackground),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.later', 'لاحقاً')),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.pop(context);
              await ph.openAppSettings();
            },
            icon: const Icon(Icons.settings_applications, size: 18),
            label: Text(_tr('location_permission.app_settings', 'إعدادات التطبيق')),
            style: ElevatedButton.styleFrom(
              backgroundColor: secondaryRed,
              foregroundColor: white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  /// Dialog: Permission permanently denied (system blocked)
  Future<void> _showPermanentlyDeniedDialog(BuildContext context) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: secondaryRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.settings, color: secondaryRed, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _tr('location_permission.manual_enable', 'تفعيل يدوي مطلوب'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr(
                'location_permission.permanently_denied_message',
                'تم رفض إذن الموقع بشكل دائم. يجب السماح يدوياً من إعدادات التطبيق',
              ),
              style: const TextStyle(fontSize: 15, height: 1.4),
            ),
            const SizedBox(height: 16),
            _buildSettingsInstructions(forBackground: false),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.cancel', 'إلغاء')),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.pop(context);
              await ph.openAppSettings();
            },
            icon: const Icon(Icons.settings_applications, size: 18),
            label: Text(_tr('location_permission.open_app_settings', 'فتح الإعدادات')),
            style: ElevatedButton.styleFrom(
              backgroundColor: secondaryRed,
              foregroundColor: white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingsInstructions({bool forBackground = false}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.blue.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: Colors.blue, size: 18),
              const SizedBox(width: 8),
              Text(
                _tr('location_permission.how_to_enable', 'كيفية التفعيل:'),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Colors.blue.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (Platform.isIOS) ...[
            _buildStep('1', _tr('location_permission.ios_step1', 'اضغط على "فتح الإعدادات" أدناه')),
            _buildStep('2', _tr('location_permission.ios_step2', 'اختر "الموقع"')),
            _buildStep(
              '3',
              forBackground
                  ? _tr('location_permission.ios_step3_always', 'اختر "دائماً"')
                  : _tr('location_permission.ios_step3', 'اختر "أثناء استخدام التطبيق"'),
            ),
          ] else ...[
            _buildStep('1', _tr('location_permission.android_step1', 'اضغط على "فتح الإعدادات" أدناه')),
            _buildStep('2', _tr('location_permission.android_step2', 'اختر "الأذونات"')),
            _buildStep('3', _tr('location_permission.android_step3', 'اختر "الموقع"')),
            _buildStep(
              '4',
              forBackground
                  ? _tr(
                      'location_permission.android_step4_always',
                      'اختر "السماح طوال الوقت"',
                    )
                  : _tr(
                      'location_permission.android_step4',
                      'فعّل "السماح فقط أثناء استخدام التطبيق"',
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: Colors.blue,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  color: white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}