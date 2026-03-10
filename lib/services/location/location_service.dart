import 'dart:async';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/services/location/storage/location_storage.dart';
import 'package:food_app/config/service_areas_config.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import 'google_places_service.dart';

enum LocationPermissionStatus {
  granted,
  denied,
  permanentlyDenied,
  serviceDisabled,
  unknown,
}

class LocationService {
  static final LocationService _instance = LocationService._internal();
  factory LocationService() => _instance;
  LocationService._internal();

  final _locationStorage = LocationStorage();
  final _placesService = GooglePlacesService();
  
  final _locationController = StreamController<LocationModel>.broadcast();
  final _permissionController = StreamController<LocationPermissionStatus>.broadcast();
  final _serviceAreaController = StreamController<ServiceAreaResult>.broadcast();
  
  Stream<LocationModel> get locationStream => _locationController.stream;
  Stream<LocationPermissionStatus> get permissionStream => _permissionController.stream;
  Stream<ServiceAreaResult> get serviceAreaStream => _serviceAreaController.stream;

  LocationModel? _currentLocation;
  LocationPermissionStatus _permissionStatus = LocationPermissionStatus.unknown;
  ServiceAreaResult? _currentServiceArea;
  StreamSubscription<Position>? _positionStreamSubscription;

  /// Initialize - Call once in main()
  Future<void> initialize() async {
    if (kDebugMode) print('🌍 [LocationService] Initializing...');
    
    // Load service areas configuration
    await ServiceAreasConfig.initialize();
    if (kDebugMode) print('📍 [LocationService] Loaded ${ServiceAreasConfig.availableAreas.length} service areas');
    
    // Load cached location
    _currentLocation = await _locationStorage.getCurrentLocation();
    if (_currentLocation != null) {
      _locationController.add(_currentLocation!);
      
      // Check if cached location is in service area
      _currentServiceArea = checkServiceArea(_currentLocation!);
      _serviceAreaController.add(_currentServiceArea!);
      
      if (kDebugMode) {
        print('📦 [LocationService] Loaded cached: ${_currentLocation!.city}');
        print('🎯 [LocationService] Service available: ${_currentServiceArea!.isAvailable}');
      }
    }
    
    // Check permission status
    await _checkPermissionStatus();
    
    // ✅ NEW: Auto-fetch location if permission is granted
    if (_permissionStatus == LocationPermissionStatus.granted) {
      if (kDebugMode) print('🔄 [LocationService] Permission granted, auto-fetching location...');
      
      // Fetch in background without blocking initialization
      Future.delayed(const Duration(milliseconds: 500), () async {
        try {
          await getCurrentLocation();
        } catch (e) {
          if (kDebugMode) print('⚠️ [LocationService] Auto-fetch failed: $e');
        }
      });
    }
    
    if (kDebugMode) print('✅ [LocationService] Initialized');
  }

  /// Request permission
  Future<LocationPermissionStatus> requestPermission() async {
    if (kDebugMode) print('🔐 [LocationService] Requesting permission...');
    
    // Check if service enabled
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _permissionStatus = LocationPermissionStatus.serviceDisabled;
      _permissionController.add(_permissionStatus);
      return _permissionStatus;
    }

    // Check permission
    LocationPermission permission = await Geolocator.checkPermission();
    
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    
    // Update status
    if (permission == LocationPermission.deniedForever) {
      _permissionStatus = LocationPermissionStatus.permanentlyDenied;
    } else if (permission == LocationPermission.denied) {
      _permissionStatus = LocationPermissionStatus.denied;
    } else if (permission == LocationPermission.whileInUse || 
               permission == LocationPermission.always) {
      _permissionStatus = LocationPermissionStatus.granted;
      await _startLocationUpdates();
    }
    
    _permissionController.add(_permissionStatus);
    return _permissionStatus;
  }

  /// Get current location (force refresh)
  Future<LocationModel?> getCurrentLocation() async {
    if (kDebugMode) print('📍 [LocationService] Getting current location...');
    
    // Check permission
    if (_permissionStatus != LocationPermissionStatus.granted) {
      final status = await requestPermission();
      if (kDebugMode) print('🔐 Permission status: $status');
      if (status != LocationPermissionStatus.granted) {
        if (kDebugMode) print('❌ Permission denied, returning cached');
        return _currentLocation;
      }
    }

    try {
      if (kDebugMode) print('⏳ Calling Geolocator.getCurrentPosition...');
      
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 30),
      );

      if (kDebugMode) print('📌 Got position: ${position.latitude}, ${position.longitude}');

      final location = await _placesService.reverseGeocode(
        position.latitude,
        position.longitude,
      );

      if (kDebugMode) print('🏠 Reverse geocode result: ${location?.fullAddress}');

      if (location != null) {
        _currentLocation = location;
        _locationController.add(location);
        await _locationStorage.saveCurrentLocation(location);
        await _locationStorage.addToRecentLocations(location);
        
        // Check service area
        _currentServiceArea = checkServiceArea(location);
        _serviceAreaController.add(_currentServiceArea!);
        
        if (kDebugMode) {
          print('✅ [LocationService] Location updated: ${location.fullAddress}');
          print('🎯 [LocationService] Service available: ${_currentServiceArea!.isAvailable}');
          if (!_currentServiceArea!.isAvailable) {
            print('📍 [LocationService] Nearest area: ${_currentServiceArea!.nearestArea?.cityName} (${_currentServiceArea!.distanceKm?.toStringAsFixed(1)} km)');
          }
        }
      }

      return location;
    } catch (e) {
      if (kDebugMode) print('❌ [LocationService] Error getting location: $e');
      return _currentLocation;
    }
  }

  /// Check if location is within service area
  ServiceAreaResult checkServiceArea(LocationModel location) {
    return ServiceAreasConfig.checkLocation(location);
  }

  /// Get default location for initial map display
  LocationModel getDefaultLocation() {
    // If user has cached location, use it
    if (_currentLocation != null) {
      return _currentLocation!;
    }
    
    // Otherwise, use first service area as default
    final defaultArea = ServiceAreasConfig.getDefaultArea();
    return LocationModel(
      latitude: defaultArea.centerPoint.latitude,
      longitude: defaultArea.centerPoint.longitude,
      address: defaultArea.cityName,
      city: defaultArea.cityName,
      country: defaultArea.countryName,
    );
  }

  /// Start continuous location updates
  Future<void> _startLocationUpdates() async {
    if (kDebugMode) print('📡 [LocationService] Starting updates...');
    
    await _positionStreamSubscription?.cancel();
    
    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 50,
    );
    
    _positionStreamSubscription = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(
      (Position position) async {
        final location = await _placesService.reverseGeocode(
          position.latitude,
          position.longitude,
        );

        if (location != null) {
          _currentLocation = location;
          _locationController.add(location);
          await _locationStorage.saveCurrentLocation(location);
          
          // Check service area
          _currentServiceArea = checkServiceArea(location);
          _serviceAreaController.add(_currentServiceArea!);
          
          if (kDebugMode) print('📍 [LocationService] Updated: ${location.fullAddress}');
        }
      },
      onError: (error) {
        if (kDebugMode) print('❌ [LocationService] Stream error: $error');
      },
    );
  }

  /// Stop updates
  Future<void> stopLocationUpdates() async {
    await _positionStreamSubscription?.cancel();
    _positionStreamSubscription = null;
    if (kDebugMode) print('⏹️ [LocationService] Stopped updates');
  }

  /// Check permission status
  Future<void> _checkPermissionStatus() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _permissionStatus = LocationPermissionStatus.serviceDisabled;
      _permissionController.add(_permissionStatus);
      return;
    }

    LocationPermission permission = await Geolocator.checkPermission();
    
    if (permission == LocationPermission.deniedForever) {
      _permissionStatus = LocationPermissionStatus.permanentlyDenied;
    } else if (permission == LocationPermission.denied) {
      _permissionStatus = LocationPermissionStatus.denied;
    } else if (permission == LocationPermission.whileInUse || 
               permission == LocationPermission.always) {
      _permissionStatus = LocationPermissionStatus.granted;
    } else {
      _permissionStatus = LocationPermissionStatus.unknown;
    }
    
    _permissionController.add(_permissionStatus);
  }

  /// Get last known location (instant, from cache)
  LocationModel? get lastKnownLocation => _currentLocation;
  
  /// Get permission status
  LocationPermissionStatus get permissionStatus => _permissionStatus;
  
  /// Get current service area status
  ServiceAreaResult? get currentServiceArea => _currentServiceArea;

  /// Open settings
  Future<void> openAppSettings() => Geolocator.openAppSettings();
  Future<void> openLocationSettings() => Geolocator.openLocationSettings();

  void dispose() {
    _positionStreamSubscription?.cancel();
    _locationController.close();
    _permissionController.close();
    _serviceAreaController.close();
  }
}