import 'package:flutter/material.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/config/service_areas_config.dart';
import 'package:food_app/services/location/address_details_form.dart';
import 'package:food_app/services/location/address_type_dialog.dart';
import 'package:food_app/services/location/location_permission_handler.dart';
import 'package:food_app/services/location/location_search_page.dart';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:geolocator/geolocator.dart';
import '../../services/location/google_places_service.dart';
import '../../providers/location_provider.dart';
import 'package:food_app/theme/app_colors.dart';


String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class GoogleMapsLocationPicker extends ConsumerStatefulWidget {
  final LocationModel? initialLocation;

  const GoogleMapsLocationPicker({super.key, this.initialLocation});

  @override
  ConsumerState<GoogleMapsLocationPicker> createState() =>
      _GoogleMapsLocationPickerState();
}

class _GoogleMapsLocationPickerState
    extends ConsumerState<GoogleMapsLocationPicker>
    with WidgetsBindingObserver {
  GoogleMapController? _mapController;
  late LatLng _currentPosition;
  String _currentAddress = _tr('maps.getting_location', 'جاري تحديد الموقع...');
  bool _isLoadingAddress = false;
  ServiceAreaResult? _currentServiceArea;
  bool _isWaitingForGPS = false;
  bool _locationRequestInProgress = false;
  int _googleMapGeneration = 0;

  final GooglePlacesService _placesService = GooglePlacesService();
  final LocationPermissionHandler _permissionHandler =
      LocationPermissionHandler();

  bool _isValidCoordinate(double value) => value.isFinite;

  bool _isValidMapPoint(LatLng point) {
    return _isValidCoordinate(point.latitude) &&
        _isValidCoordinate(point.longitude) &&
        point.latitude >= -90 &&
        point.latitude <= 90 &&
        point.longitude >= -180 &&
        point.longitude <= 180;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Set initial position
    if (widget.initialLocation != null) {
      final candidate = LatLng(
        widget.initialLocation!.latitude,
        widget.initialLocation!.longitude,
      );
      if (_isValidMapPoint(candidate)) {
        _currentPosition = candidate;
        _currentAddress = widget.initialLocation!.fullAddress;
      } else {
        final defaultArea = ServiceAreasConfig.getDefaultArea();
        _currentPosition = defaultArea.centerPoint;
        _currentAddress = defaultArea.cityName;
      }
    } else {
      final lastKnown = ref.read(lastKnownLocationProvider);
      if (lastKnown != null) {
        final candidate = LatLng(lastKnown.latitude, lastKnown.longitude);
        if (_isValidMapPoint(candidate)) {
          _currentPosition = candidate;
          _currentAddress = lastKnown.fullAddress;
        } else {
          final defaultArea = ServiceAreasConfig.getDefaultArea();
          _currentPosition = defaultArea.centerPoint;
          _currentAddress = defaultArea.cityName;
        }
      } else {
        final defaultArea = ServiceAreasConfig.getDefaultArea();
        _currentPosition = defaultArea.centerPoint;
        _currentAddress = defaultArea.cityName;
      }
    }

    // ✅ Auto-fetch when map opens (if location not already fetched)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final lastKnown = ref.read(lastKnownLocationProvider);
      if (lastKnown == null) {
        // Location never fetched, try to get it
        _getCurrentLocation();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.resumed && _isWaitingForGPS) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        if (_locationRequestInProgress) return;
        setState(() {
          _googleMapGeneration++;
          _mapController = null;
        });
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (!mounted) return;
        await _checkAndFetchLocation();
      });
    }
  }

  Future<void> _checkAndFetchLocation() async {
    if (!mounted) return;

    if (_permissionHandler.isPermissionFlowInProgress) return;

    final result = await _permissionHandler.resumeAfterGpsSettings(context);
    _isWaitingForGPS = false;

    if (result == LocationPermissionResult.granted && mounted) {
      try {
        await ref.read(locationActionsProvider).getCurrentLocation();
      } catch (_) {}
      final location = ref.read(lastKnownLocationProvider);
      if (location != null) {
        _applyLocationOnMap(location);
      }
      return;
    }

    if (!await Geolocator.isLocationServiceEnabled()) return;

    final permission = await Geolocator.checkPermission();
    if (permission != LocationPermission.always &&
        permission != LocationPermission.whileInUse) {
      return;
    }
    final locationService = ref.read(locationServiceProvider);
    final location = await locationService.getCurrentLocation();
    if (location != null && mounted) {
      _applyLocationOnMap(location);
    }
  }

  void _applyLocationOnMap(LocationModel location) {
    final newPosition = LatLng(location.latitude, location.longitude);
    if (!_isValidMapPoint(newPosition)) return;

    _mapController?.animateCamera(CameraUpdate.newLatLngZoom(newPosition, 16));

    _currentServiceArea = ServiceAreasConfig.checkLocation(location);

    setState(() {
      _currentPosition = newPosition;
      _currentAddress = location.fullAddress;
    });
  }

  void _onCameraMove(CameraPosition position) {
    if (_isValidMapPoint(position.target)) {
      _currentPosition = position.target;
    }
  }

  Future<void> _onCameraIdle() async {
    if (!_isValidMapPoint(_currentPosition)) return;
    await _getAddressFromLatLng(_currentPosition);
  }

  Future<void> _getAddressFromLatLng(LatLng position) async {
    if (!_isValidMapPoint(position)) {
      if (mounted) {
        setState(() {
          _currentAddress = _tr('maps.unknown_location', 'موقع غير معروف');
          _isLoadingAddress = false;
        });
      }
      return;
    }

    setState(() => _isLoadingAddress = true);

    try {
      final location = await _placesService
          .reverseGeocode(position.latitude, position.longitude)
          .timeout(const Duration(seconds: 10));

      if (location != null && mounted) {
        _currentServiceArea = ServiceAreasConfig.checkLocation(location);

        setState(() {
          _currentAddress = location.fullAddress;
          _isLoadingAddress = false;
        });
      } else if (mounted) {
        setState(() {
          _currentAddress = _tr('maps.unknown_location', 'موقع غير معروف');
          _isLoadingAddress = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _currentAddress = _tr('maps.unknown_location', 'موقع غير معروف');
          _isLoadingAddress = false;
        });
      }
    }
  }

  Future<void> _getCurrentLocation() async {
    if (_locationRequestInProgress) return;

    final wasGpsDisabled = !await Geolocator.isLocationServiceEnabled();
    if (mounted) {
      setState(() => _isWaitingForGPS = wasGpsDisabled);
    }
    if (!mounted) return;

    _locationRequestInProgress = true;
    final LocationPermissionResult result;
    try {
      result = await _permissionHandler.requestLocationAccessForFeature(
        context,
      );
    } finally {
      _locationRequestInProgress = false;
    }

    if (!mounted) return;

    if (result == LocationPermissionResult.granted) {
      _isWaitingForGPS = false;
      final locationService = ref.read(locationServiceProvider);
      final location = await locationService.getCurrentLocation();
      if (location != null && mounted) {
        _applyLocationOnMap(location);
      }
      return;
    }

    // Denied, denied-forever, and settings-guide cancel are finished flows.
    // Keeping this true lets map lifecycle resumes re-open the same dialog.
    setState(() => _isWaitingForGPS = false);
  }

  Future<void> _confirmLocation() async {
    setState(() => _isLoadingAddress = true);

    final location = await _placesService.reverseGeocode(
      _currentPosition.latitude,
      _currentPosition.longitude,
    );

    if (location != null && mounted) {
      final serviceArea = ServiceAreasConfig.checkLocation(location);

      if (!serviceArea.isAvailable) {
        setState(() => _isLoadingAddress = false);
        _showServiceUnavailableDialog();
        return;
      }

      final addressType = await AddressTypeDialog.show(context);

      if (addressType != null && mounted) {
        final savedAddress = await AddressDetailsForm.show(
          context,
          location: location,
          addressType: addressType,
        );

        if (savedAddress != null && mounted) {
          await ref.read(locationActionsProvider).saveAddress(savedAddress);
          Navigator.pop(context, location);
        } else {
          setState(() => _isLoadingAddress = false);
        }
      } else {
        setState(() => _isLoadingAddress = false);
      }
    } else if (mounted) {
      setState(() => _isLoadingAddress = false);
    }
  }

  void _showServiceUnavailableDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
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
                _tr('maps.service_unavailable', 'الخدمة غير متوفرة'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Text(
          _tr(
            'maps.not_available_in_area',
            'نعتذر، نحن لا نقدم خدماتنا في هذه المنطقة حالياً',
          ),
          style: const TextStyle(fontSize: 15),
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

  @override
  Widget build(BuildContext context) {
    final isInServiceArea = _currentServiceArea?.isAvailable ?? true;

    return Scaffold(
      backgroundColor: greyBg,
      body: Stack(
        children: [
          // Google Map
          GoogleMap(
            key: ValueKey('maps_picker_$_googleMapGeneration'),
            initialCameraPosition: CameraPosition(
              target: _currentPosition,
              zoom: 16,
            ),
            onMapCreated: (controller) => _mapController = controller,
            onCameraMove: _onCameraMove,
            onCameraIdle: _onCameraIdle,
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
          ),

          // Center marker pin
          Align(
            alignment: Alignment.center,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 50),
              child: Icon(
                Icons.location_on,
                size: 50,
                color: isInServiceArea ? secondaryRed : AppColors.primary,
                shadows: const [
                  Shadow(
                    color: Colors.black26,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
            ),
          ),

          // Warning banner when outside service area
          if (!isInServiceArea)
            Positioned(
              top: 80,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: white,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _tr('maps.outside_service_area', 'خارج منطقة الخدمة'),
                        style: const TextStyle(
                          color: white,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

          // Top buttons
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  // Back button
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),

                  const Spacer(),

                  // Search button
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.search, color: black),
                      onPressed: () async {
                        final selectedLocation =
                            await Navigator.push<LocationModel>(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const LocationSearchPage(),
                              ),
                            );

                        if (selectedLocation != null && mounted) {
                          final newPosition = LatLng(
                            selectedLocation.latitude,
                            selectedLocation.longitude,
                          );
                          if (!_isValidMapPoint(newPosition)) return;

                          _mapController?.animateCamera(
                            CameraUpdate.newLatLngZoom(newPosition, 16),
                          );

                          setState(() {
                            _currentPosition = newPosition;
                            _currentAddress = selectedLocation.fullAddress;
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          // My location — sits above the fixed confirm panel
          Positioned(
            bottom: 270,
            right: 16,
            child: Material(
              color: AppColors.canvas,
              shape: const CircleBorder(),
              elevation: 2,
              shadowColor: AppColors.scrim.withValues(alpha: 0.2),
              child: IconButton(
                icon: const Icon(Icons.my_location, color: AppColors.primary),
                onPressed: _getCurrentLocation,
              ),
            ),
          ),
          // Fixed bottom panel — always shows confirm button (no clipped ListView sheet)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Material(
              color: AppColors.canvas,
              elevation: 12,
              shadowColor: AppColors.scrim.withValues(alpha: 0.18),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 36,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.hairline,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _tr(
                          'maps.where_to_deliver',
                          'Where should we deliver?',
                        ),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                          height: 1.25,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isInServiceArea
                              ? AppColors.surfaceSoft
                              : AppColors.primary.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isInServiceArea
                                ? AppColors.hairlineSoft
                                : AppColors.primary.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppColors.canvas,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.place_rounded,
                                color: isInServiceArea
                                    ? AppColors.primary
                                    : AppColors.primaryActive,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _tr(
                                      'maps.selected_location',
                                      'Selected location',
                                    ),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  _isLoadingAddress
                                      ? const SizedBox(
                                          height: 16,
                                          width: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppColors.primary,
                                          ),
                                        )
                                      : Text(
                                          _currentAddress,
                                          style: TextStyle(
                                            color: isInServiceArea
                                                ? AppColors.body
                                                : AppColors.primary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            height: 1.3,
                                          ),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: FilledButton(
                          onPressed:
                              _isLoadingAddress ? null : _confirmLocation,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            disabledBackgroundColor: AppColors.primaryDisabled,
                            foregroundColor: AppColors.onPrimary,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _isLoadingAddress
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    color: AppColors.onPrimary,
                                    strokeWidth: 2.2,
                                  ),
                                )
                              : Text(
                                  _tr(
                                    'maps.confirm_location',
                                    'Confirm location',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mapController?.dispose();
    super.dispose();
  }
}
