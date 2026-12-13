import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:easy_localization/easy_localization.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/widgets/delivery/driver_background_location_disclosure.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';
import 'package:food_app/theme/app_colors.dart';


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
  static final LocationPermissionHandler _instance =
      LocationPermissionHandler._internal();
  factory LocationPermissionHandler() => _instance;
  LocationPermissionHandler._internal();

  /// Driver-only: user tapped "I agree" on the prominent background disclosure.
  static const String _backgroundDisclosureKey =
      'driver_background_location_disclosure_accepted';
  static const String _backgroundDisclosureDeclinedKey =
      'driver_background_location_disclosure_declined';

  int _denialCount = 0;

  /// Set after the user returns from device GPS/location settings (not app settings).
  bool _preferSystemPermissionPrompt = false;

  /// Prevents lifecycle handlers from opening app settings while GPS flow runs.
  bool _permissionFlowInProgress = false;

  /// Tracks in-app permission overlays so we never pop real routes (e.g. map page).
  int _permissionOverlayDepth = 0;
  bool _manualSettingsDialogVisible = false;

  /// Get current denial count (for checking outside)
  int get denialCount => _denialCount;

  bool get isPermissionFlowInProgress => _permissionFlowInProgress;

  static bool _isForegroundGranted(LocationPermission permission) {
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  /// After returning from system settings — dismiss stale popups, re-check grant.
  Future<bool> recheckAfterResume() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    await _dismissStalePermissionOverlayIfOpen();
    final permission = await Geolocator.checkPermission();
    if (_isForegroundGranted(permission)) {
      _denialCount = 0;
      return true;
    }
    return false;
  }

  /// Called from lifecycle when user returns after enabling GPS — OS sheet only.
  Future<LocationPermissionResult> resumeAfterGpsSettings(
    BuildContext context,
  ) async {
    if (isPermissionFlowInProgress) {
      return LocationPermissionResult.denied;
    }
    await _dismissStalePermissionOverlayIfOpen();
    if (!await Geolocator.isLocationServiceEnabled()) {
      final openSettings = await _showGPSDisabledDialog(context);
      if (openSettings != true || !context.mounted) {
        return LocationPermissionResult.serviceDisabled;
      }
      await _openLocationSettingsAndWait();
      if (!context.mounted || !await Geolocator.isLocationServiceEnabled()) {
        return LocationPermissionResult.serviceDisabled;
      }
    }
    var permission = await Geolocator.checkPermission();
    if (_isForegroundGranted(permission)) {
      _denialCount = 0;
      return LocationPermissionResult.granted;
    }
    if (!context.mounted) return LocationPermissionResult.denied;
    // Do not push App Settings after a denial (App Store 5.1.1(iv)).
    return _requestOsLocationPermission(
      context,
      afterGps: true,
      showSettingsOnDeniedForever: false,
    );
  }

  /// Driver map / tracking — same as [resumeAfterGpsSettings] but includes background flow.
  Future<LocationPermissionResult> resumeDriverAfterGpsSettings(
    BuildContext context,
  ) async {
    if (isPermissionFlowInProgress) {
      return LocationPermissionResult.denied;
    }
    await _dismissStalePermissionOverlayIfOpen();
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationPermissionResult.serviceDisabled;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.always) {
      _denialCount = 0;
      return LocationPermissionResult.granted;
    }
    if (permission == LocationPermission.deniedForever) {
      return _handleDeniedForever(context, forBackground: true);
    }
    if (!context.mounted) return LocationPermissionResult.denied;
    _preferSystemPermissionPrompt = true;
    return requestDriverTrackingLocationAccess(context);
  }

  Future<void> _waitForAppResume({
    bool requireLifecycleRoundTrip = false,
  }) async {
    final binding = WidgetsBinding.instance;
    if (!requireLifecycleRoundTrip &&
        binding.lifecycleState == AppLifecycleState.resumed) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return;
    }

    final leftAppCompleter = Completer<void>();
    final resumedCompleter = Completer<void>();
    var leftApp = binding.lifecycleState != AppLifecycleState.resumed;
    if (leftApp && !leftAppCompleter.isCompleted) {
      leftAppCompleter.complete();
    }

    final observer = _ResumeLifecycleObserver((state) {
      if (state != AppLifecycleState.resumed) {
        leftApp = true;
        if (!leftAppCompleter.isCompleted) {
          leftAppCompleter.complete();
        }
        return;
      }

      if (!requireLifecycleRoundTrip || leftApp) {
        if (!resumedCompleter.isCompleted) resumedCompleter.complete();
      }
    });
    binding.addObserver(observer);
    try {
      if (requireLifecycleRoundTrip && !leftApp) {
        await leftAppCompleter.future.timeout(
          const Duration(seconds: 3),
          onTimeout: () {},
        );
        if (!leftApp) {
          await Future<void>.delayed(const Duration(milliseconds: 300));
          return;
        }
      }

      await resumedCompleter.future.timeout(
        const Duration(minutes: 2),
        onTimeout: () {},
      );
    } finally {
      binding.removeObserver(observer);
    }
    await Future<void>.delayed(const Duration(milliseconds: 400));
  }

  Future<void> _openAppSettingsAndWait() async {
    await ph.openAppSettings();
    await _waitForAppResume(requireLifecycleRoundTrip: true);
    await _dismissStalePermissionOverlayIfOpen();
  }

  Future<void> _openLocationSettingsAndWait() async {
    await Geolocator.openLocationSettings();
    await _waitForAppResume(requireLifecycleRoundTrip: true);
    await _dismissStalePermissionOverlayIfOpen();
    if (await Geolocator.isLocationServiceEnabled()) {
      _preferSystemPermissionPrompt = true;
    }
  }

  bool _consumePreferSystemPermissionPrompt() {
    final value = _preferSystemPermissionPrompt;
    _preferSystemPermissionPrompt = false;
    return value;
  }

  /// OS allow / deny / while-in-use sheet — app settings only if blocked forever.
  Future<LocationPermissionResult> _requestOsLocationPermission(
    BuildContext context, {
    bool afterGps = false,
    bool forBackground = false,
    bool showSettingsOnDeniedForever = true,
  }) async {
    if (afterGps) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (!context.mounted) return LocationPermissionResult.denied;
    final permission = await Geolocator.requestPermission();
    return _finalizePermissionResult(
      context,
      permission,
      forBackground: forBackground,
      showSettingsOnDeniedForever: showSettingsOnDeniedForever,
    );
  }

  Future<LocationPermissionResult> _finalizePermissionResult(
    BuildContext context,
    LocationPermission permission, {
    bool forBackground = false,
    bool showSettingsOnDeniedForever = true,
  }) async {
    final granted = forBackground
        ? permission == LocationPermission.always
        : _isForegroundGranted(permission);
    if (granted) {
      _denialCount = 0;
      return LocationPermissionResult.granted;
    }
    if (permission == LocationPermission.deniedForever) {
      if (!showSettingsOnDeniedForever) {
        return LocationPermissionResult.permanentlyDenied;
      }
      return _handleDeniedForever(context, forBackground: forBackground);
    }
    if (permission == LocationPermission.denied) {
      _denialCount++;
      return LocationPermissionResult.denied;
    }
    return LocationPermissionResult.denied;
  }

  /// iOS / Android blocked the system sheet — guide user to app settings.
  Future<LocationPermissionResult> _handleDeniedForever(
    BuildContext context, {
    bool forBackground = false,
    bool repeatedDenial = false,
  }) async {
    if (!context.mounted) {
      return LocationPermissionResult.permanentlyDenied;
    }

    final openSettings = await _showPermanentlyDeniedDialog(
      context,
      forBackground: forBackground,
      repeatedDenial: repeatedDenial,
    );
    if (openSettings != true || !context.mounted) {
      return LocationPermissionResult.permanentlyDenied;
    }

    await _openAppSettingsAndWait();
    if (!context.mounted) {
      return LocationPermissionResult.permanentlyDenied;
    }

    final permission = await Geolocator.checkPermission();
    if (forBackground) {
      if (permission == LocationPermission.always) {
        _denialCount = 0;
        return LocationPermissionResult.granted;
      }
    } else if (_isForegroundGranted(permission)) {
      _denialCount = 0;
      return LocationPermissionResult.granted;
    }

    return LocationPermissionResult.permanentlyDenied;
  }

  void _popDialog(BuildContext dialogContext, [bool? result]) {
    Navigator.of(dialogContext, rootNavigator: true).pop(result);
  }

  Future<T?> _showPermissionOverlay<T>(
    BuildContext context, {
    required Widget Function(BuildContext dialogContext) builder,
    bool barrierDismissible = false,
  }) async {
    _permissionOverlayDepth++;
    try {
      if (!context.mounted) return null;
      return showDialog<T>(
        context: context,
        barrierDismissible: barrierDismissible,
        useRootNavigator: true,
        builder: builder,
      );
    } finally {
      if (_permissionOverlayDepth > 0) {
        _permissionOverlayDepth--;
      }
    }
  }

  /// Only pops a tracked permission overlay — never the map or other screens.
  Future<void> _dismissStalePermissionOverlayIfOpen() async {
    if (_permissionOverlayDepth <= 0) return;

    final rootContext = AppInitializationService.navigatorKey?.currentContext;
    if (rootContext == null || !rootContext.mounted) return;

    final navigator = Navigator.of(rootContext, rootNavigator: true);
    if (!navigator.canPop()) return;

    navigator.pop();
    if (_permissionOverlayDepth > 0) {
      _permissionOverlayDepth--;
    }
  }

  /// Driver-only: live map + order tracking (background location).
  /// Prominent disclosure is shown before any OS location prompt; never to clients.
  Future<LocationPermissionResult> requestDriverTrackingLocationAccess(
    BuildContext context,
  ) async {
    if (!context.mounted) return LocationPermissionResult.denied;
    if (_permissionFlowInProgress) {
      return LocationPermissionResult.denied;
    }

    _permissionFlowInProgress = true;
    try {
      return await _requestDriverTrackingLocationAccessImpl(context);
    } finally {
      _permissionFlowInProgress = false;
    }
  }

  Future<LocationPermissionResult> _requestDriverTrackingLocationAccessImpl(
    BuildContext context,
  ) async {
    final gpsReady = await _ensureLocationServiceEnabled(context);
    if (!gpsReady) {
      return LocationPermissionResult.serviceDisabled;
    }

    if (!context.mounted) return LocationPermissionResult.denied;

    final afterGps = _consumePreferSystemPermissionPrompt();

    final disclosureAccepted = await ensureDriverBackgroundDisclosureAccepted(
      context,
    );
    if (!disclosureAccepted) {
      return LocationPermissionResult.denied;
    }

    if (!context.mounted) return LocationPermissionResult.denied;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.deniedForever) {
      return _handleDeniedForever(context, forBackground: true);
    }

    if (!_isForegroundGranted(permission)) {
      final osResult = await _requestOsLocationPermission(
        context,
        afterGps: afterGps,
      );
      if (osResult != LocationPermissionResult.granted) {
        return osResult;
      }
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.whileInUse) {
      await _requestBackgroundLocationPermission();
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.always) {
      _denialCount = 0;
      return LocationPermissionResult.granted;
    }
    if (permission == LocationPermission.whileInUse) {
      _denialCount = 0;
      return LocationPermissionResult.granted;
    }

    if (permission == LocationPermission.deniedForever) {
      return _handleDeniedForever(context, forBackground: true);
    }

    return LocationPermissionResult.denied;
  }

  /// Used by tracking when no [BuildContext] is available.
  /// Never requests background permission without in-app disclosure.
  Future<bool> ensureDriverTrackingLocationAccess() async {
    if (!await hasDriverBackgroundDisclosureAccepted()) {
      return false;
    }

    final context = AppInitializationService.navigatorKey?.currentContext;
    if (context != null && context.mounted) {
      final result = await requestDriverTrackingLocationAccess(context);
      return result == LocationPermissionResult.granted;
    }

    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always;
  }

  /// Client / general: while-in-use only (address, nearby stores). No background disclosure.
  ///
  /// Never shows a post-deny Settings sheet by default (App Store 5.1.1(iv)).
  /// Use [offerSettingsWhenBlocked] only for an explicit user action.
  Future<LocationPermissionResult> requestLocationAccess(
    BuildContext context, {
    bool offerSettingsWhenBlocked = false,
  }) async {
    if (_permissionFlowInProgress) {
      return LocationPermissionResult.denied;
    }

    _permissionFlowInProgress = true;
    try {
      final gpsReady = await _ensureLocationServiceEnabled(context);
      if (!gpsReady) {
        return LocationPermissionResult.serviceDisabled;
      }

      if (!context.mounted) return LocationPermissionResult.denied;

      final afterGps = _consumePreferSystemPermissionPrompt();
      var permission = await Geolocator.checkPermission();
      if (_isForegroundGranted(permission)) {
        _denialCount = 0;
        return LocationPermissionResult.granted;
      }
      if (permission == LocationPermission.deniedForever) {
        if (!offerSettingsWhenBlocked) {
          return LocationPermissionResult.permanentlyDenied;
        }
        return _handleDeniedForever(context);
      }

      return _requestOsLocationPermission(
        context,
        afterGps: afterGps,
        showSettingsOnDeniedForever: offerSettingsWhenBlocked,
      );
    } finally {
      _permissionFlowInProgress = false;
    }
  }

  /// Explicit map / "use my location" action — may offer Settings if blocked.
  Future<LocationPermissionResult> requestLocationAccessForFeature(
    BuildContext context,
  ) {
    return requestLocationAccess(context, offerSettingsWhenBlocked: true);
  }

  /// Waits until GPS is on or the user cancels. Re-checks after returning from settings.
  Future<bool> _ensureLocationServiceEnabled(BuildContext context) async {
    if (await Geolocator.isLocationServiceEnabled()) {
      return true;
    }

    while (context.mounted) {
      if (await Geolocator.isLocationServiceEnabled()) {
        return true;
      }

      final openSettings = await _showGPSDisabledDialog(context);
      if (openSettings != true || !context.mounted) {
        return false;
      }

      await _openLocationSettingsAndWait();
      if (!context.mounted) return false;

      if (await Geolocator.isLocationServiceEnabled()) {
        return true;
      }
    }

    return false;
  }

  /// Dialog: GPS is disabled
  Future<bool> _showGPSDisabledDialog(BuildContext context) async {
    final result = await _showPermissionOverlay<bool>(
      context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.location_off,
                color: AppColors.primary,
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _tr('location_permission.gps_disabled', 'GPS غير مفعّل'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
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
                          ? _tr(
                              'location_permission.ios_gps_hint',
                              'الإعدادات > الخصوصية > خدمات الموقع',
                            )
                          : _tr(
                              'location_permission.android_gps_hint',
                              'الإعدادات > الموقع > تشغيل',
                            ),
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.blue.shade700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => _popDialog(dialogContext, false),
            child: Text(_tr('common.cancel', 'إلغاء')),
          ),
          ElevatedButton.icon(
            onPressed: () => _popDialog(dialogContext, true),
            icon: const Icon(Icons.settings, size: 18),
            label: Text(
              _tr(
                'location_permission.open_location_settings',
                'فتح إعدادات الموقع',
              ),
            ),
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

    return result ?? false;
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
      await _setBackgroundDisclosureDeclined(true);
      return false;
    }
    await _setBackgroundDisclosureDeclined(false);
    await _setBackgroundDisclosureAccepted();
    return true;
  }

  Future<bool> hasDriverBackgroundDisclosureAccepted() async {
    return _hasBackgroundDisclosureAccepted();
  }

  Future<bool> hasDriverBackgroundDisclosureDeclined() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_backgroundDisclosureDeclinedKey) ?? false;
  }

  Future<void> _setBackgroundDisclosureDeclined(bool declined) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_backgroundDisclosureDeclinedKey, declined);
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
    return DriverBackgroundLocationDisclosure.show(context);
  }

  /// Feature-context notice when OS will not show the system sheet anymore.
  /// Avoids "reconsider your denial" language (App Store 5.1.1(iv)).
  Future<bool> _showPermanentlyDeniedDialog(
    BuildContext context, {
    bool forBackground = false,
    bool repeatedDenial = false,
  }) async {
    if (_manualSettingsDialogVisible) return false;

    _manualSettingsDialogVisible = true;
    try {
      final title = forBackground
          ? _tr(
              'location_permission.feature_needs_background',
              'Background location needed',
            )
          : _tr(
              'location_permission.feature_needs_location',
              'Location needed for this feature',
            );
      final message = forBackground
          ? _tr(
              'location_permission.background_feature_message',
              'Live delivery tracking needs location set to Always in Settings, so it keeps working while you deliver.',
            )
          : _tr(
              'location_permission.feature_message',
              'This feature needs location access. You can turn it on in Settings if you want to continue.',
            );
      final result = await _showPermissionOverlay<bool>(
        context,
        builder: (dialogContext) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4D6),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.location_on_rounded,
                  color: Color(0xFF8A6A00),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                message,
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: Color(0xFF3A3A3A),
                ),
              ),
              const SizedBox(height: 18),
              FilledButton(
                onPressed: () => _popDialog(dialogContext, true),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFC63232),
                  foregroundColor: white,
                  minimumSize: const Size.fromHeight(46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  _tr('location_permission.open_app_settings', 'Open Settings'),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              TextButton(
                onPressed: () => _popDialog(dialogContext, false),
                child: Text(
                  _tr('location_permission.decline', 'Not now'),
                  style: const TextStyle(
                    color: Color(0xFF5C5C5C),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      return result ?? false;
    } finally {
      _manualSettingsDialogVisible = false;
    }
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
              const Icon(Icons.info_outline, color: Colors.blue, size: 18),
              const SizedBox(width: 8),
              Text(
                _tr('location_permission.how_to_enable', 'How to enable:'),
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
            _buildStep(
              '1',
              _tr('location_permission.ios_step1', 'Tap "Open settings" below'),
            ),
            _buildStep(
              '2',
              _tr('location_permission.ios_step2', 'Choose "Location"'),
            ),
            _buildStep(
              '3',
              forBackground
                  ? _tr(
                      'location_permission.ios_step3_always',
                      'Select "Always"',
                    )
                  : _tr(
                      'location_permission.ios_step3',
                      'Select "While Using the App"',
                    ),
            ),
          ] else ...[
            _buildStep(
              '1',
              _tr(
                'location_permission.android_step1',
                'Tap "Open settings" below',
              ),
            ),
            _buildStep(
              '2',
              _tr('location_permission.android_step2', 'Choose "Permissions"'),
            ),
            _buildStep(
              '3',
              _tr('location_permission.android_step3', 'Choose "Location"'),
            ),
            _buildStep(
              '4',
              forBackground
                  ? _tr(
                      'location_permission.android_step4_always',
                      'Select "Allow all the time"',
                    )
                  : _tr(
                      'location_permission.android_step4',
                      'Enable "Allow only while using the app"',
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
            decoration: const BoxDecoration(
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

class _ResumeLifecycleObserver with WidgetsBindingObserver {
  _ResumeLifecycleObserver(this._onResumed);

  final ValueChanged<AppLifecycleState> _onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _onResumed(state);
  }
}
