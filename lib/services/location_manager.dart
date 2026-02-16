// services/location_manager.dart
// ignore_for_file: empty_catches

import 'dart:async';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class LocationData {
  final String city;
  final String street;
  final double latitude;
  final double longitude;
  final DateTime timestamp; // ✅ When location was saved
  
  LocationData({
    required this.city,
    required this.street,
    required this.latitude,
    required this.longitude,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
  
  Map<String, dynamic> toJson() => {
    'city': city,
    'street': street,
    'latitude': latitude,
    'longitude': longitude,
    'timestamp': timestamp.toIso8601String(),
  };
  
  factory LocationData.fromJson(Map<String, dynamic> json) {
    return LocationData(
      city: json['city'] ?? '',
      street: json['street'] ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
      timestamp: json['timestamp'] != null 
          ? DateTime.parse(json['timestamp']) 
          : DateTime.now(),
    );
  }
  
  @override
  String toString() => '$city, $street (Lat: $latitude, Lng: $longitude)';
  
  bool get isValid => city.isNotEmpty && street.isNotEmpty && latitude != 0.0 && longitude != 0.0;
  
  // ✅ Check if location is too old (expired after 15 min)
    bool get isExpired {
      final minutesSinceUpdate = DateTime.now().difference(timestamp).inMinutes;
      return minutesSinceUpdate >= 15; // Expires after 15 minutes
    }
      
  // ✅ Check if location is stale (older than 30 minutes)
  bool get isStale {
    final minutesSinceUpdate = DateTime.now().difference(timestamp).inMinutes;
    return minutesSinceUpdate >= 30;
  }
    // NEW PROPERTY
    bool get isValidForOrder {
      return isValid && !isExpired;
    }
  // ✅ Get human-readable time ago
  String get timeAgo {
    final diff = DateTime.now().difference(timestamp);
    
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hour${diff.inHours > 1 ? 's' : ''} ago';
    return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
  }
}

class LocationManager {
  static final LocationManager _instance = LocationManager._internal();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  
  final _locationController = StreamController<LocationData>.broadcast();
  Stream<LocationData> get locationStream => _locationController.stream;
  
  static const String _cityKey = 'user_city';
  static const String _streetKey = 'user_street';
  static const String _latitudeKey = 'user_latitude';
  static const String _longitudeKey = 'user_longitude';
  static const String _timestampKey = 'user_location_timestamp'; // ✅ NEW

  LocationManager._internal();

  factory LocationManager() => _instance;

  // ✅ UPDATED: Store with timestamp
  Future<void> updateLocation(LocationData location) async {
    try {
      if (!location.isValid) {
        throw ArgumentError('Invalid location data: $location');
      }
      
      final timestamp = DateTime.now();
      final locationWithTimestamp = LocationData(
        city: location.city,
        street: location.street,
        latitude: location.latitude,
        longitude: location.longitude,
        timestamp: timestamp,
      );
      
      await Future.wait([
        _storage.write(key: _cityKey, value: location.city),
        _storage.write(key: _streetKey, value: location.street),
        _storage.write(key: _latitudeKey, value: location.latitude.toString()),
        _storage.write(key: _longitudeKey, value: location.longitude.toString()),
        _storage.write(key: _timestampKey, value: timestamp.toIso8601String()), // ✅ Save timestamp
      ]);
      
      _locationController.add(locationWithTimestamp);
    } catch (e) {
      rethrow;
    }
  }

  // ✅ UPDATED: Get location with timestamp
  Future<LocationData?> getStoredLocation() async {
    try {
      final city = await _storage.read(key: _cityKey);
      final street = await _storage.read(key: _streetKey);
      final latString = await _storage.read(key: _latitudeKey);
      final lngString = await _storage.read(key: _longitudeKey);
      final timestampString = await _storage.read(key: _timestampKey); // ✅ Read timestamp
      
      if (city == null || street == null || latString == null || lngString == null) {
        return null;
      }
      
      final latitude = double.tryParse(latString) ?? 0.0;
      final longitude = double.tryParse(lngString) ?? 0.0;
      
      // ✅ Parse timestamp
      DateTime timestamp = DateTime.now();
      if (timestampString != null) {
        try {
          timestamp = DateTime.parse(timestampString);
        } catch (e) {
          timestamp = DateTime.now();
        }
      }
      
      return LocationData(
        city: city, 
        street: street,
        latitude: latitude,
        longitude: longitude,
        timestamp: timestamp,
      );
    } catch (e) {
      return null;
    }
  }

  // ✅ UPDATED: Check if valid AND not expired
  Future<bool> hasStoredLocation() async {
    final location = await getStoredLocation();
    return location != null && location.isValid && !location.isExpired;
  }
  
  // ✅ NEW: Get valid location (not expired), returns null if expired
  Future<LocationData?> getValidLocation() async {
    final location = await getStoredLocation();
    if (location == null || !location.isValid || location.isExpired) {
      return null;
    }
    return location;
  }
// NEW METHOD - Get location valid for order placement
Future<LocationData?> getLocationForOrder() async {
  final location = await getStoredLocation();
  if (location == null) {
    return null; // No location at all
  }
  
  if (!location.isValidForOrder) {
    // Clear expired location (following the pattern from getValidLocation)
    await clearLocation();
    return null; // Location exists but is expired
  }
  
  return location;
}
  // ✅ NEW: Check if location needs refresh
  Future<bool> needsRefresh() async {
    final location = await getStoredLocation();
    if (location == null || !location.isValid) {
      return true;
    }
    return location.isExpired || location.isStale;
  }
  
  // ✅ NEW: Clear stored location
  Future<void> clearLocation() async {
    try {
      await Future.wait([
        _storage.delete(key: _cityKey),
        _storage.delete(key: _streetKey),
        _storage.delete(key: _latitudeKey),
        _storage.delete(key: _longitudeKey),
        _storage.delete(key: _timestampKey),
      ]);
    } catch (e) {
    }
  }

  // ✅ NEW: Save manual location (for when GPS fails)
  Future<void> saveManualLocation(String city, String street) async {
    try {
      final timestamp = DateTime.now();
      
      // Save with default coordinates (0.0, 0.0) since this is manual entry
      await Future.wait([
        _storage.write(key: _cityKey, value: city),
        _storage.write(key: _streetKey, value: street),
        _storage.write(key: _latitudeKey, value: '0.0'),
        _storage.write(key: _longitudeKey, value: '0.0'),
        _storage.write(key: _timestampKey, value: timestamp.toIso8601String()),
      ]);
      
      final location = LocationData(
        city: city,
        street: street,
        latitude: 0.0,
        longitude: 0.0,
        timestamp: timestamp,
      );
      
      _locationController.add(location);
    } catch (e) {
      rethrow;
    }
  }

  void dispose() {
    _locationController.close();
  }
}