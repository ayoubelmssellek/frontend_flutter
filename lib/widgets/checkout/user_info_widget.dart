// ignore_for_file: empty_catches

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/services/location_manager.dart';
import 'package:food_app/services/location_service.dart' as core_service;
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:food_app/providers/auth_providers.dart';
import 'verification_dialog.dart';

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

class UserInfoWidget extends ConsumerStatefulWidget {
  final Map<String, dynamic> userData;

  const UserInfoWidget({super.key, required this.userData});

  @override
  ConsumerState<UserInfoWidget> createState() => _UserInfoWidgetState();
}

class _UserInfoWidgetState extends ConsumerState<UserInfoWidget> {
  final core_service.LocationService _locationService = core_service.LocationService();
  final LocationManager _locationManager = LocationManager();

  String _city = _tr('common.loading', 'جاري التحميل...');
  String _street = '';
  bool _isLoadingLocation = false;
  StreamSubscription? _locationSub;
  core_service.LocationError? _currentError;
  Map<String, dynamic>? _currentUserData;
  Timer? _verificationDialogTimer;
  bool _hasAutoDialogBeenShown = false;

  // ✅ NEW: Controllers for manual address input
  final TextEditingController _manualStreetController = TextEditingController();
  final TextEditingController _manualCityController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _currentUserData = widget.userData;
    _initializeLocation();
    
    // Show verification dialog if user is unverified after 2-second delay
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final status = _currentUserData?['status']?.toString() ?? 'unverified';
      if ((status == 'unverified' || status == 'pending') && !_hasAutoDialogBeenShown) {
        _verificationDialogTimer = Timer(const Duration(seconds: 2), () {
          if (mounted && !_hasAutoDialogBeenShown) {
            _showVerificationDialog(autoShow: true);
            _hasAutoDialogBeenShown = true;
          }
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshUserDataOnReturn();
    });
  }

  Future<void> _refreshUserDataOnReturn() async {
    try {
      final currentStatus = _currentUserData?['status']?.toString() ?? 'unverified';
      if (currentStatus == 'unverified' || currentStatus == 'pending') {
        final freshUserData = await ref.refresh(currentUserProvider.future);
        
        if (freshUserData != null && freshUserData['success'] == true) {
          setState(() {
            _currentUserData = freshUserData['data'];
          });
        }
      }
    } catch (e) {
      // Handle error silently
    }
  }

  void _initializeLocation() async {
    _locationSub = _locationManager.locationStream.listen(
      _updateLocationFromStream,
    );

    await _refreshLocationOnEntry();
  }

  void _updateLocationFromStream(LocationData location) {
    if (mounted) {
      setState(() {
        _city = location.city;
        _street = location.street;
        _currentError = null;
      });
    }
  }

  Future<void> _refreshLocationOnEntry() async {
    if (_isLoadingLocation) return;

    setState(() => _isLoadingLocation = true);

    try {
      await _locationService.refreshAndStoreLocation();
    } on core_service.LocationException catch (e) {
      _handleLocationException(e);
    } catch (e) {
      _handleLocationError();
    } finally {
      if (mounted) {
        setState(() => _isLoadingLocation = false);
      }
    }
  }

  Future<void> _refreshLocation() async {
    if (_isLoadingLocation) return;

    setState(() => _isLoadingLocation = true);

    try {
      await _locationService.refreshAndStoreLocation();
    } on core_service.LocationException catch (e) {
      _handleLocationException(e);
    } catch (e) {
      _handleLocationError();
    } finally {
      if (mounted) {
        setState(() => _isLoadingLocation = false);
      }
    }
  }

  void _handleLocationException(core_service.LocationException exception) {
    _currentError = exception.error;

    if (mounted) {
      setState(() {
        _city = _tr('home_app_bar.location_error', 'خطأ في الموقع');
        _street = _tr('home_app_bar.tap_to_retry', 'انقر لإعادة المحاولة');
      });
    }

    switch (exception.error) {
      case core_service.LocationError.serviceDisabled:
        _showEnableLocationDialog();
        break;
      case core_service.LocationError.permissionDenied:
        _showLocationPermissionDialog();
        break;
      case core_service.LocationError.permissionPermanentlyDenied:
        _showManualPermissionDialog();
        break;
      case core_service.LocationError.unknown:
        _handleLocationError();
        break;
    }
  }

  void _handleLocationError() {
    if (mounted) {
      setState(() {
        _city = _tr('home_app_bar.location_error', 'خطأ في الموقع');
        _street = _tr('home_app_bar.tap_to_retry', 'انقر لإعادة المحاولة');
      });
    }
  }

  void _showLocationDialog() {
    showDialog(
      context: context,
      builder: (_) => LocationDialog(
        city: _city,
        street: _street,
        isLoading: _isLoadingLocation,
        onRefresh: _refreshLocation,
        hasPermanentError: _currentError == core_service.LocationError.permissionPermanentlyDenied,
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

  void _showVerificationDialog({bool autoShow = false}) {
    final status = _currentUserData?['status']?.toString() ?? 'unverified';
    
    if (status == 'approved') {
      return;
    }
    
    if (autoShow) {
      _hasAutoDialogBeenShown = true;
    }
    
    if (_currentUserData != null && mounted) {
      _verificationDialogTimer?.cancel();
      VerificationDialog.showVerificationRequiredDialog(context, _currentUserData!, ref);
    }
  }

  // ✅ UPDATED: Show manual address input with Dakhla as default city
  void _showManualAddressInput() {
    // Pre-fill city with "Dakhla"
    _manualCityController.text = 'Dakhla';
    
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.edit_location_alt,
                  size: 30,
                  color: primaryYellow,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _tr('user_info_widget.enter_address_manually', 'إدخال العنوان يدوياً'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: black,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _tr('user_info_widget.manual_address_description', 'أدخل عنوان التوصيل الخاص بك'),
                style: const TextStyle(
                  fontSize: 14,
                  color: greyText,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              // ✅ City field - READ ONLY, always "Dakhla"
              TextField(
                controller: _manualCityController,
                readOnly: true, // ✅ Can't edit, always Dakhla
                decoration: InputDecoration(
                  labelText: _tr('user_info_widget.city', 'المدينة'),
                  prefixIcon: Icon(Icons.location_city, color: primaryYellow),
                  filled: true,
                  fillColor: lightGrey, // Gray background to show it's read-only
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: lightGrey),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: lightGrey),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _manualStreetController,
                decoration: InputDecoration(
                  labelText: _tr('user_info_widget.street_address', 'عنوان الشارع'),
                  prefixIcon: Icon(Icons.home, color: primaryYellow),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: primaryYellow, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        _manualCityController.clear();
                        _manualStreetController.clear();
                        Navigator.pop(context);
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: lightGrey),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        _tr('common.cancel', 'إلغاء'),
                        style: const TextStyle(
                          color: black,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () async {
                        // ✅ City is always "Dakhla", just validate street
                        final street = _manualStreetController.text.trim();
                        
                        if (street.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                _tr('user_info_widget.please_enter_street', 'يرجى إدخال عنوان الشارع'),
                              ),
                              backgroundColor: secondaryRed,
                            ),
                          );
                          return;
                        }
                        
                        // ✅ Always save with "Dakhla" as city
                        await _locationManager.saveManualLocation('Dakhla', street);
                        
                        setState(() {
                          _city = 'Dakhla';
                          _street = street;
                          _currentError = null;
                        });
                        
                        _manualCityController.clear();
                        _manualStreetController.clear();
                        Navigator.pop(context);
                        
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              _tr('user_info_widget.address_saved', 'تم حفظ العنوان بنجاح'),
                            ),
                            backgroundColor: Colors.green,
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryYellow,
                        foregroundColor: black,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        _tr('user_info_widget.save_address', 'حفظ العنوان'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEnableLocationDialog() {
    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: primaryYellow.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_off_rounded,
                size: 30,
                color: primaryYellow,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _tr('location_service.enable_location_title', 'تمكين خدمات الموقع'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: black,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _getEnableLocationDescription(),
              style: const TextStyle(
                fontSize: 14,
                color: greyText,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: lightGrey),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _tr('location_service.not_now', 'ليس الآن'),
                      style: const TextStyle(
                        color: black,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      _tr('location_service.enable_location', 'تمكين الموقع'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
      
      await Future.delayed(const Duration(seconds: 2));
      
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled && mounted) {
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
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: secondaryRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_on_rounded,
                size: 30,
                color: secondaryRed,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _tr('location_service.location_access_title', 'الوصول إلى الموقع'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: black,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _getLocationAccessDescription(),
              style: const TextStyle(
                fontSize: 14,
                color: greyText,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: lightGrey),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _tr('location_service.deny', 'رفض'),
                      style: const TextStyle(
                        color: black,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      _tr('location_service.allow', 'السماح'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: secondaryRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.settings, size: 30, color: secondaryRed),
            ),
            const SizedBox(height: 16),
            Text(
              _getManualPermissionTitle(),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: black,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _getManualPermissionDescription(),
              style: const TextStyle(
                fontSize: 14,
                color: greyText,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: lightGrey),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _tr('common.cancel', 'إلغاء'),
                      style: const TextStyle(
                        color: black,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      _tr('location_service.open_settings', 'فتح الإعدادات'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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
    _verificationDialogTimer?.cancel();
    _manualStreetController.dispose();
    _manualCityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userName = _currentUserData?['name']?.toString() ?? _tr('user_info_widget.user', 'مستخدم');
    final userPhone = _currentUserData?['number_phone']?.toString() ?? _tr('user_info_widget.phone_not_available', 'الهاتف غير متوفر');
    final status = _currentUserData?['status']?.toString() ?? _tr('user_info_widget.not_available', 'غير متوفر');

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: secondaryRed.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.person, color: secondaryRed, size: 14),
              ),
              const SizedBox(width: 6),
              Text(
                _tr('user_info_widget.user_information', 'معلومات المستخدم'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: black,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // User Name and Phone
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      userName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: black,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      userPhone,
                      style: const TextStyle(
                        color: greyText,
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () {
                  if (status == 'unverified' || status == 'pending') {
                    _showVerificationDialog(autoShow: false);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: status == 'approved' 
                        ? primaryYellow.withOpacity(0.1)
                        : secondaryRed.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: status == 'approved' 
                          ? primaryYellow.withOpacity(0.3)
                          : secondaryRed.withOpacity(0.3),
                      width: 1,
                    ),
                  ),
                  child: Text(
                    status == 'approved' 
                        ? _tr('user_info_widget.verified', 'موثق') 
                        : (status == 'pending' 
                            ? _tr('user_info_widget.pending', 'قيد المراجعة')
                            : _tr('user_info_widget.unverified', 'غير موثق')),
                    style: TextStyle(
                      color: status == 'approved' ? Color(0xFF008000) : secondaryRed,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Delivery Address
          GestureDetector(
            onTap: _showLocationDialog,
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: lightGrey,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.location_on_outlined, 
                    size: 14, 
                    color: _getAddressColor(),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _tr('user_info_widget.delivery_address', 'عنوان التوصيل'),
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                            color: black,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _getLocationDisplayText(),
                          style: TextStyle(
                            color: _getAddressColor(),
                            fontSize: 10,
                            fontWeight: _currentError == core_service.LocationError.permissionPermanentlyDenied ? FontWeight.w600 : FontWeight.normal,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: _isLoadingLocation ? null : _refreshLocation,
                    icon: _isLoadingLocation
                        ? SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: secondaryRed,
                            ),
                          )
                        : Icon(Icons.refresh, size: 14, color: secondaryRed),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 24,
                      maxWidth: 24,
                      minHeight: 24,
                      maxHeight: 24,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
          ),
          
        // ✅ NEW: Manual Address Input Button - ONLY show on iOS when there's an error
        if (defaultTargetPlatform == TargetPlatform.iOS &&
            (_currentError != null || 
            _city == _tr('home_app_bar.location_error', 'خطأ في الموقع') ||
            _city.contains('Failed') ||
            _city.contains('disabled') ||
            _city.contains('permission')))
          ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _showManualAddressInput,
                icon: Icon(Icons.edit_location_alt, size: 14, color: primaryYellow),
                label: Text(
                  _tr('user_info_widget.enter_address_manually', 'إدخال العنوان يدوياً'),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: black,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                  side: BorderSide(color: primaryYellow.withOpacity(0.5)),
                  backgroundColor: primaryYellow.withOpacity(0.05),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Color _getAddressColor() {
    if (_currentError == core_service.LocationError.permissionPermanentlyDenied) {
      return secondaryRed;
    }
    if (_city == _tr('home_app_bar.location_error', 'خطأ في الموقع') ||
        _city == _tr('common.loading', 'جاري التحميل...') ||
        _city.contains('Getting your location') ||
        _city.contains('Failed') ||
        _city.contains('disabled') ||
        _city.contains('permission')) {
      return primaryYellow;
    }
    return greyText;
  }

  String _getLocationDisplayText() {
    if (_city == _tr('home_app_bar.getting_location', 'جاري الحصول على الموقع...') ||
        _city == _tr('common.loading', 'جاري التحميل...') ||
        _city.contains('Getting your location')) {
      return _tr('user_info_widget.getting_location', 'جاري الحصول على الموقع...');
    }
    if (_city == _tr('home_app_bar.location_error', 'خطأ في الموقع')) {
      return _city;
    }
    if (_street.isNotEmpty) {
      return '$_city, $_street';
    }
    return _city;
  }
}

class LocationDialog extends StatelessWidget {
  final String city;
  final String street;
  final bool isLoading;
  final VoidCallback onRefresh;
  final bool hasPermanentError;

  const LocationDialog({
    super.key,
    required this.city,
    required this.street,
    required this.isLoading,
    required this.onRefresh,
    required this.hasPermanentError,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: hasPermanentError 
                    ? secondaryRed.withOpacity(0.1)
                    : primaryYellow.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.location_on,
                color: hasPermanentError ? secondaryRed : primaryYellow,
                size: 30,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _tr('home_app_bar.current_location', 'الموقع الحالي'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: black,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: greyBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: lightGrey),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.location_pin,
                    color: hasPermanentError ? secondaryRed : primaryYellow,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$city, $street',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: hasPermanentError ? secondaryRed : black,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isLoading
                              ? _tr('home_app_bar.updating_location', 'جاري تحديث الموقع...')
                              : (hasPermanentError
                                    ? _tr('home_app_bar.permission_permanently_denied', 'تم رفض إذن الموقع بشكل دائم')
                                    : _tr('home_app_bar.automatically_updated', 'تم التحديث تلقائياً')),
                          style: const TextStyle(
                            fontSize: 11,
                            color: greyText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isLoading ? null : onRefresh,
                icon: isLoading 
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: white,
                        ),
                      )
                    : Icon(Icons.refresh, size: 16),
                label: Text(
                  isLoading 
                      ? _tr('home_app_bar.updating_location', 'جاري تحديث الموقع...')
                      : _tr('home_app_bar.refresh_location', 'تحديث الموقع')
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: secondaryRed,
                  foregroundColor: white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
              ),
            ),
            const SizedBox(height: 8),
            
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                _tr('home_app_bar.close', 'إغلاق'),
                style: const TextStyle(
                  color: black,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}