import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/services/location/storage/location_storage.dart';
import 'package:food_app/services/location/location_permission_handler.dart';
import 'package:food_app/config/service_areas_config.dart';
import '../services/location/location_service.dart';

// Location Service Provider
final locationServiceProvider = Provider<LocationService>((ref) {
  return LocationService();
});

// Current Location Stream Provider
final currentLocationProvider = StreamProvider<LocationModel?>((ref) {
  final locationService = ref.watch(locationServiceProvider);
  return locationService.locationStream;
});

// Permission Status Stream Provider
final locationPermissionProvider = StreamProvider<LocationPermissionStatus>((ref) {
  final locationService = ref.watch(locationServiceProvider);
  return locationService.permissionStream;
});

// Service Area Status Stream Provider
final serviceAreaProvider = StreamProvider<ServiceAreaResult?>((ref) {
  final locationService = ref.watch(locationServiceProvider);
  return locationService.serviceAreaStream;
});

// Last Known Location Provider (sync, instant)
final lastKnownLocationProvider = Provider<LocationModel?>((ref) {
  final locationService = ref.watch(locationServiceProvider);
  return locationService.lastKnownLocation;
});

// Current Service Area Status Provider (sync, instant)
final currentServiceAreaProvider = Provider<ServiceAreaResult?>((ref) {
  final locationService = ref.watch(locationServiceProvider);
  return locationService.currentServiceArea;
});

// Check if user is in service area
final isInServiceAreaProvider = Provider<bool>((ref) {
  final serviceArea = ref.watch(currentServiceAreaProvider);
  return serviceArea?.isAvailable ?? false;
});

// Saved Addresses Provider
final savedAddressesProvider = FutureProvider<List<SavedAddressModel>>((ref) async {
  final storage = LocationStorage();
  return await storage.getSavedAddresses();
});

// Recent Locations Provider
final recentLocationsProvider = FutureProvider<List<LocationModel>>((ref) async {
  final storage = LocationStorage();
  return await storage.getRecentLocations();
});

// Selected Location State Provider (for checkout, etc.)
final selectedLocationProvider = StateProvider<LocationModel?>((ref) => null);

// Available Service Areas Provider
final availableServiceAreasProvider = Provider<List<ServiceArea>>((ref) {
  return ServiceAreasConfig.getActiveAreas();
});

// Location Actions Provider
final locationActionsProvider = Provider<LocationActions>((ref) {
  return LocationActions(ref);
});

class LocationActions {
  final Ref ref;
  
  LocationActions(this.ref);
  
  /// After the user returns from system settings (client home / map).
  Future<bool> tryResumeAfterSettings() async {
    final handler = LocationPermissionHandler();
    if (handler.isPermissionFlowInProgress) return false;
    if (!await handler.recheckAfterResume()) return false;
    try {
      await ref.read(locationServiceProvider).getCurrentLocation();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ✅ NEW: Request permission with smart dialogs (for UI)
  Future<LocationPermissionStatus> requestPermissionWithDialogs(BuildContext context) async {
    final handler = LocationPermissionHandler();
    final result = await handler.requestLocationAccess(context);
    
    final service = ref.read(locationServiceProvider);
    
    switch (result) {
      case LocationPermissionResult.granted:
        // Auto-fetch location
        await service.getCurrentLocation();
        return LocationPermissionStatus.granted;
        
      case LocationPermissionResult.serviceDisabled:
        return LocationPermissionStatus.serviceDisabled;
        
      case LocationPermissionResult.permanentlyDenied:
        return LocationPermissionStatus.permanentlyDenied;
        
      case LocationPermissionResult.denied:
        return LocationPermissionStatus.denied;
    }
  }
  
  // Request permission (basic, no dialogs)
  Future<LocationPermissionStatus> requestPermission() async {
    final service = ref.read(locationServiceProvider);
    return await service.requestPermission();
  }
  
  // Get current location (force refresh)
  Future<LocationModel?> getCurrentLocation() async {
    final service = ref.read(locationServiceProvider);
    return await service.getCurrentLocation();
  }
  
  // Check if a location is in service area
  ServiceAreaResult checkServiceArea(LocationModel location) {
    final service = ref.read(locationServiceProvider);
    return service.checkServiceArea(location);
  }
  
  // Get default location (smart fallback)
  LocationModel getDefaultLocation() {
    final service = ref.read(locationServiceProvider);
    return service.getDefaultLocation();
  }
  
  // Select location for use (e.g., in checkout)
  void selectLocation(LocationModel location) {
    ref.read(selectedLocationProvider.notifier).state = location;
  }
  
  // Save address
  Future<void> saveAddress(SavedAddressModel address) async {
    final storage = LocationStorage();
    await storage.saveAddress(address);
    ref.invalidate(savedAddressesProvider);
  }
  
  // Delete address
  Future<void> deleteAddress(String id) async {
    final storage = LocationStorage();
    await storage.deleteAddress(id);
    ref.invalidate(savedAddressesProvider);
  }
  
  // Open settings
  Future<void> openAppSettings() async {
    final service = ref.read(locationServiceProvider);
    await service.openAppSettings();
  }
  
  Future<void> openLocationSettings() async {
    final service = ref.read(locationServiceProvider);
    await service.openLocationSettings();
  }
  
  // Refresh service areas from API (future use)
  Future<void> refreshServiceAreas() async {
    await ServiceAreasConfig.initialize();
    ref.invalidate(availableServiceAreasProvider);
  }
}