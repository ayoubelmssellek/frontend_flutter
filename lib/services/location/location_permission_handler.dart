import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:easy_localization/easy_localization.dart';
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

  int _denialCount = 0;

  /// Get current denial count (for checking outside)
  int get denialCount => _denialCount;

  /// Main method: Request location access with smart handling
  Future<LocationPermissionResult> requestLocationAccess(BuildContext context) async {
    // Step 1: Check if GPS is enabled
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      final enabled = await _showGPSDisabledDialog(context);
      if (!enabled) {
        return LocationPermissionResult.serviceDisabled;
      }
      final recheckService = await Geolocator.isLocationServiceEnabled();
      if (!recheckService) {
        return LocationPermissionResult.serviceDisabled;
      }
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

      // Request permission from system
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
            onPressed: () async {
              Navigator.pop(context, true);
              await Geolocator.openLocationSettings();
            },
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

  /// Dialog: Permission denied 3+ times (with manual settings guide)
  Future<void> _showRepeatedDenialDialog(BuildContext context) async {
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
            _buildSettingsInstructions(),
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
            _buildSettingsInstructions(),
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

  Widget _buildSettingsInstructions() {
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
            _buildStep('3', _tr('location_permission.ios_step3', 'اختر "أثناء استخدام التطبيق"')),
          ] else ...[
            _buildStep('1', _tr('location_permission.android_step1', 'اضغط على "فتح الإعدادات" أدناه')),
            _buildStep('2', _tr('location_permission.android_step2', 'اختر "الأذونات"')),
            _buildStep('3', _tr('location_permission.android_step3', 'اختر "الموقع"')),
            _buildStep('4', _tr('location_permission.android_step4', 'فعّل "السماح فقط أثناء استخدام التطبيق"')),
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