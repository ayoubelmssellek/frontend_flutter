// widgets/home_app_bar.dart
// ignore_for_file: empty_catches

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/services/location_manager.dart';
import 'package:food_app/services/location_service.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;

// Color Palette from Home Page
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class HomeAppBar extends StatefulWidget {
  final VoidCallback? onLocationError;

  const HomeAppBar({super.key, this.onLocationError});

  @override
  State<HomeAppBar> createState() => _HomeAppBarState();
}

class _HomeAppBarState extends State<HomeAppBar> {
  final LocationService _locationService = LocationService();
  final LocationManager _locationManager = LocationManager();

  String _city = _tr('common.loading', 'جاري التحميل...');
  String _street = '';
  bool _isLoadingLocation = false;
  StreamSubscription? _locationSub;
  LocationError? _currentError;
  
  // ✅ NEW: Static flag to track if initial app load is complete
  static bool _hasCompletedInitialLoad = false;

  @override
  void initState() {
    super.initState();
    _initializeLocation();
  }

  void _initializeLocation() async {
    // Listen for location updates
    _locationSub = _locationManager.locationStream.listen(
      _updateLocationFromStream,
    );

    // Load initial location
    await _loadSavedLocation();
  }

  void _updateLocationFromStream(LocationData location) {
    if (mounted) {
      setState(() {
        _city = location.city;
        _street = location.street;
        _currentError = null; // Clear any previous errors
      });
    }
  }

  // ✅ UPDATED: Added check for initial load
  Future<void> _loadSavedLocation() async {
    try {
      final location = await _locationManager.getValidLocation();
      if (mounted) {
        setState(() {
          if (location != null) {
            _city = location.city;
            _street = location.street;
            _currentError = null;
            
            if (location.isStale) {
            }
          } else {
            _city = _tr('home_app_bar.getting_location', 'جاري الحصول على الموقع...');
            _street = '';
            
            // ✅ NEW: Only refresh and show dialogs AFTER initial app load
            if (_hasCompletedInitialLoad) {
              _refreshLocation();
            }
          }
        });
      }
    } catch (e) {
      // ✅ NEW: Only show error dialog AFTER initial app load
      if (_hasCompletedInitialLoad) {
        _handleLocationError();
      } else {
        // Still update UI even on first load
        if (mounted) {
          setState(() {
            _city = _tr('home_app_bar.location_error', 'خطأ في الموقع');
            _street = _tr('home_app_bar.tap_to_retry', 'انقر لإعادة المحاولة');
          });
        }
      }
    } finally {
      // ✅ NEW: Mark initial load as complete
      if (!_hasCompletedInitialLoad) {
        _hasCompletedInitialLoad = true;
      }
    }
  }
  
  // ✅ UPDATED: Added check for initial load
  Future<void> _refreshLocation() async {
    if (_isLoadingLocation) return;

    setState(() => _isLoadingLocation = true);

    try {
      await _locationService.refreshAndStoreLocation();
      // Stream will update the UI automatically via _updateLocationFromStream
    } on LocationException catch (e) {
      // ✅ NEW: Only show dialogs AFTER initial load
      if (_hasCompletedInitialLoad) {
        _handleLocationException(e);
      } else {
        // Still update error state for UI
        _currentError = e.error;
        if (mounted) {
          setState(() {
            _city = _tr('home_app_bar.location_error', 'خطأ في الموقع');
            _street = _tr('home_app_bar.tap_to_retry', 'انقر لإعادة المحاولة');
          });
        }
      }
    } catch (e) {
      // ✅ NEW: Only show dialogs AFTER initial load
      if (_hasCompletedInitialLoad) {
        _handleLocationError();
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingLocation = false);
      }
    }
  }

  // ✅ UPDATED: Added check for initial load before showing dialogs
  void _handleLocationException(LocationException exception) {
    _currentError = exception.error;

    if (mounted) {
      setState(() {
        _city = _tr('home_app_bar.location_error', 'خطأ في الموقع');
        _street = _tr('home_app_bar.tap_to_retry', 'انقر لإعادة المحاولة');
      });
    }

    // ✅ NEW: Show appropriate dialog only AFTER initial load
    if (_hasCompletedInitialLoad) {
      switch (exception.error) {
        case LocationError.serviceDisabled:
          _showEnableLocationDialog();
          break;
        case LocationError.permissionDenied:
          _showLocationPermissionDialog();
          break;
        case LocationError.permissionPermanentlyDenied:
          _showManualPermissionDialog();
          break;
        case LocationError.unknown:
          _handleLocationError();
          break;
      }
    }

    widget.onLocationError?.call();
  }

  void _handleLocationError() {
    if (mounted) {
      setState(() {
        _city = _tr('home_app_bar.location_error', 'خطأ في الموقع');
        _street = _tr('home_app_bar.tap_to_retry', 'انقر لإعادة المحاولة');
      });
    }
    widget.onLocationError?.call();
  }

  void _showLocationDialog() {
    showDialog(
      context: context,
      builder: (_) => LocationDialog(
        city: _city,
        street: _street,
        isLoading: _isLoadingLocation,
        onRefresh: _refreshLocation,
        hasPermanentError:
            _currentError == LocationError.permissionPermanentlyDenied,
        onOpenSettings: _showLocationSettingsDialog,
      ),
    );
  }

  void _showEnableLocationDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _buildEnableLocationDialog(),
    );
  }

  void _showLocationPermissionDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _buildLocationPermissionDialog(),
    );
  }

  void _showManualPermissionDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _buildManualPermissionDialog(),
    );
  }

  void _showLocationSettingsDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.settings, color: secondaryRed),
            const SizedBox(width: 8),
            Text(_tr('home_app_bar.location_settings', 'إعدادات الموقع')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _getSettingsDialogMessage(),
              style: const TextStyle(fontSize: 14, color: greyText),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: greyBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: primaryYellow, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _getSettingsDialogHint(),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.cancel', 'إلغاء')),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await Geolocator.openAppSettings();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: secondaryRed,
              foregroundColor: white,
            ),
            child: Text(_tr('home_app_bar.open_settings', 'فتح الإعدادات')),
          ),
        ],
      ),
    );
  }

  String _getSettingsDialogMessage() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _tr('home_app_bar.ios_location_settings_description', 'يرجى فتح إعدادات التطبيق والسماح بالوصول إلى الموقع');
    }
    return _tr('home_app_bar.location_settings_description', 'يرجى فتح إعدادات التطبيق والسماح بالوصول إلى الموقع');
  }

  String _getSettingsDialogHint() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _tr('home_app_bar.ios_location_settings_hint', 'الإعدادات > [اسم التطبيق] > الموقع');
    }
    return _tr('home_app_bar.location_settings_hint', 'الإعدادات > التطبيقات > [اسم التطبيق] > الأذونات > الموقع');
  }

  Widget _buildEnableLocationDialog() {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: primaryYellow.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_off_rounded,
                size: 40,
                color: primaryYellow,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _tr('location_service.enable_location_title', 'تمكين خدمات الموقع'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              _getEnableLocationDescription(),
              style: const TextStyle(fontSize: 16, color: greyText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: lightGrey),
                    ),
                    child: Text(_tr('location_service.not_now', 'ليس الآن')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      await _openLocationSettings();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondaryRed,
                      foregroundColor: white,
                    ),
                    child: Text(_tr('location_service.enable_location', 'تمكين الموقع')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _getEnableLocationDescription() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _tr('location_service.ios_enable_location_description', 'نحتاج إلى الوصول إلى موقعك لتقديم خدمة توصيل دقيقة');
    }
    return _tr('location_service.enable_location_description', 'نحتاج إلى الوصول إلى موقعك لتقديم خدمة توصيل دقيقة');
  }

  Future<void> _openLocationSettings() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await Geolocator.openAppSettings();
      } else {
        await Geolocator.openLocationSettings();
      }
      
      // Wait and check if GPS is now enabled
      await Future.delayed(const Duration(seconds: 2));
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled && mounted) {
        // GPS is enabled, try to get location
        await _refreshLocation();
      }
    } catch (e) {
    }
  }

  Widget _buildLocationPermissionDialog() {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: secondaryRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_on_rounded,
                size: 40,
                color: secondaryRed,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              _tr('location_service.location_access_title', 'الوصول إلى الموقع'),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              _getLocationAccessDescription(),
              style: const TextStyle(fontSize: 16, color: greyText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: lightGrey),
                    ),
                    child: Text(_tr('location_service.deny', 'رفض')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      await _refreshLocation();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondaryRed,
                      foregroundColor: white,
                    ),
                    child: Text(_tr('location_service.allow', 'السماح')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _getLocationAccessDescription() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _tr('location_service.ios_location_access_description', 'نحتاج إلى إذن الوصول إلى موقعك لتوصيل طلباتك');
    }
    return _tr('location_service.location_access_description', 'نحتاج إلى إذن الوصول إلى موقعك لتوصيل طلباتك');
  }

  Widget _buildManualPermissionDialog() {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: secondaryRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.settings, size: 40, color: secondaryRed),
            ),
            const SizedBox(height: 20),
            Text(
              _getManualPermissionTitle(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              _getManualPermissionDescription(),
              style: const TextStyle(fontSize: 16, color: greyText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: lightGrey),
                    ),
                    child: Text(_tr('common.cancel', 'إلغاء')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(context);
                      await Geolocator.openAppSettings();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondaryRed,
                      foregroundColor: white,
                    ),
                    child: Text(_tr('location_service.open_settings', 'فتح الإعدادات')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _getManualPermissionTitle() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _tr('location_service.ios_manual_permission_title', 'تم رفض إذن الموقع');
    }
    return _tr('location_service.manual_permission_title', 'تم رفض إذن الموقع');
  }

  String _getManualPermissionDescription() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _tr('location_service.ios_manual_permission_description', 'يرجى فتح الإعدادات وتمكين الوصول إلى الموقع يدوياً');
    }
    return _tr('location_service.manual_permission_description', 'يرجى فتح الإعدادات وتمكين الوصول إلى الموقع يدوياً');
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: _showLocationDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: lightGrey),
                    boxShadow: [
                      BoxShadow(
                        color: black.withOpacity(0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: secondaryRed.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.location_on_rounded,
                          color: _currentError ==
                                  LocationError.permissionPermanentlyDenied
                              ? secondaryRed
                              : secondaryRed,
                          size: 18,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _tr('home_app_bar.delivery_to', 'توصيل إلى'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: greyText,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _getLocationDisplayText(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _currentError ==
                                        LocationError.permissionPermanentlyDenied
                                    ? secondaryRed
                                    : black,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_drop_down_rounded,
                        color: greyText,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getLocationDisplayText() {
    if (_city == _tr('home_app_bar.getting_location', 'جاري الحصول على الموقع...') ||
        _city == _tr('common.loading', 'جاري التحميل...')) {
      return _tr('home_app_bar.getting_your_location', 'جاري الحصول على موقعك...');
    }
    if (_city == _tr('home_app_bar.location_error', 'خطأ في الموقع')) {
      return _city;
    }
    return '$_city, $_street';
  }
}

class LocationDialog extends StatelessWidget {
  final String city;
  final String street;
  final bool isLoading;
  final VoidCallback onRefresh;
  final bool hasPermanentError;
  final VoidCallback onOpenSettings;

  const LocationDialog({
    super.key,
    required this.city,
    required this.street,
    required this.isLoading,
    required this.onRefresh,
    required this.hasPermanentError,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: secondaryRed.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.location_on_rounded,
              color: hasPermanentError ? secondaryRed : secondaryRed,
              size: 22,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _tr('home_app_bar.current_location', 'الموقع الحالي'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: black,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: greyBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: lightGrey),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.location_pin,
                  color: hasPermanentError ? secondaryRed : secondaryRed,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$city, $street',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          color: hasPermanentError ? secondaryRed : black,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        isLoading
                            ? _tr('home_app_bar.updating_location', 'جاري تحديث الموقع...')
                            : (hasPermanentError
                                ? _tr('home_app_bar.permission_permanently_denied', 'تم رفض إذن الموقع بشكل دائم')
                                : _tr('home_app_bar.automatically_updated', 'تم التحديث تلقائياً')),
                        style: const TextStyle(
                          fontSize: 12,
                          color: greyText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (!hasPermanentError) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isLoading ? null : onRefresh,
                style: ElevatedButton.styleFrom(
                  backgroundColor: secondaryRed,
                  foregroundColor: white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: isLoading
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: white,
                        ),
                      )
                    : const Icon(Icons.refresh_rounded, size: 20),
                label: Text(
                  isLoading
                      ? _tr('home_app_bar.updating', 'جاري التحديث...')
                      : _tr('home_app_bar.refresh_location', 'تحديث الموقع'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (hasPermanentError) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onOpenSettings,
                style: ElevatedButton.styleFrom(
                  backgroundColor: secondaryRed,
                  foregroundColor: white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.settings_rounded, size: 20),
                label: Text(
                  _tr('home_app_bar.open_settings', 'فتح الإعدادات'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded, size: 20),
            label: Text(
              _tr('common.close', 'إغلاق'),
              style: const TextStyle(color: greyText),
            ),
          ),
        ],
      ),
    );
  }
}