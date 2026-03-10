import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:food_app/models/location_model.dart';
import 'dart:math';

/// Represents a geographic service area where the app operates
class ServiceArea {
  final String id;
  final String cityName;
  final String countryName;
  final String countryCode;
  final LatLng centerPoint;
  final double radiusKm;
  final bool isActive;

  const ServiceArea({
    required this.id,
    required this.cityName,
    required this.countryName,
    required this.countryCode,
    required this.centerPoint,
    required this.radiusKm,
    this.isActive = true,
  });

  /// ✅ NEW: Create from API JSON
  factory ServiceArea.fromJson(Map<String, dynamic> json) {
    return ServiceArea(
      id: json['id'] as String,
      cityName: json['city_name'] as String,
      countryName: json['country_name'] as String,
      countryCode: json['country_code'] as String,
      centerPoint: LatLng(
        (json['latitude'] as num).toDouble(),
        (json['longitude'] as num).toDouble(),
      ),
      radiusKm: (json['radius_km'] as num).toDouble(),
      isActive: json['is_active'] as bool? ?? true,
    );
  }

  /// ✅ NEW: Convert to JSON for API
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'city_name': cityName,
      'country_name': countryName,
      'country_code': countryCode,
      'latitude': centerPoint.latitude,
      'longitude': centerPoint.longitude,
      'radius_km': radiusKm,
      'is_active': isActive,
    };
  }

  /// Check if a point is within this service area
  bool contains(LatLng point) {
    final distance = _calculateDistance(centerPoint, point);
    return distance <= radiusKm;
  }

  /// Calculate distance between two points in kilometers
  double _calculateDistance(LatLng point1, LatLng point2) {
    const double earthRadiusKm = 6371.0;
    
    final lat1 = point1.latitude * pi / 180;
    final lat2 = point2.latitude * pi / 180;
    final dLat = (point2.latitude - point1.latitude) * pi / 180;
    final dLon = (point2.longitude - point1.longitude) * pi / 180;

    final a = sin(dLat / 2) * sin(dLat / 2) +
              cos(lat1) * cos(lat2) *
              sin(dLon / 2) * sin(dLon / 2);
    
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusKm * c;
  }

  /// Get distance from this area's center to a point
  double distanceTo(LatLng point) {
    return _calculateDistance(centerPoint, point);
  }
}

/// Configuration for all service areas
class ServiceAreasConfig {
  // ✅ This will be loaded from API
  static List<ServiceArea> _availableAreas = [
    // ✅ DEFAULT FALLBACK (if API fails)
    const ServiceArea(
      id: 'dakhla_morocco',
      cityName: 'Dakhla',
      countryName: 'Morocco',
      countryCode: 'MA',
      centerPoint: LatLng(23.6345, -15.9582),
      radiusKm: 50,
      isActive: true,
    ),
  ];

  /// ✅ Get available areas (read-only)
  static List<ServiceArea> get availableAreas => _availableAreas;

  /// ✅ Initialize service areas from API
  static Future<void> initialize() async {
    try {
      // TODO: Uncomment when backend is ready
      // final repository = ServiceAreasRepository();
      // final areas = await repository.fetchServiceAreas();
      // if (areas.isNotEmpty) {
      //   _availableAreas = areas;
      //   print('✅ [ServiceAreas] Loaded ${areas.length} areas from API');
      // }
      
      print('📍 [ServiceAreas] Using ${_availableAreas.length} service areas');
    } catch (e) {
      print('⚠️ [ServiceAreas] Failed to load from API, using defaults: $e');
      // Keep using default fallback areas
    }
  }

  /// ✅ NEW: Manually set areas (for testing or API response)
  static void setAreas(List<ServiceArea> areas) {
    _availableAreas = areas;
  }

  /// Check if a location is within any service area
  static ServiceAreaResult checkLocation(LocationModel location) {
    final point = LatLng(location.latitude, location.longitude);
    
    // Check all active service areas
    for (var area in _availableAreas.where((a) => a.isActive)) {
      if (area.contains(point)) {
        return ServiceAreaResult.available(area);
      }
    }
    
    // Not in any service area, find nearest
    final nearest = _findNearestArea(point);
    final distance = nearest.distanceTo(point);
    
    return ServiceAreaResult.unavailable(
      nearestArea: nearest,
      distanceKm: distance,
    );
  }

  /// Find the nearest service area to a point
  static ServiceArea _findNearestArea(LatLng point) {
    ServiceArea? nearest;
    double minDistance = double.infinity;
    
    for (var area in _availableAreas.where((a) => a.isActive)) {
      final distance = area.distanceTo(point);
      if (distance < minDistance) {
        minDistance = distance;
        nearest = area;
      }
    }
    
    return nearest ?? _availableAreas.first;
  }

  /// Get default service area (first active area)
  static ServiceArea getDefaultArea() {
    return _availableAreas.firstWhere(
      (area) => area.isActive,
      orElse: () => _availableAreas.first,
    );
  }

  /// Get service area by ID
  static ServiceArea? getAreaById(String id) {
    try {
      return _availableAreas.firstWhere((area) => area.id == id);
    } catch (e) {
      return null;
    }
  }

  /// Get all active service areas
  static List<ServiceArea> getActiveAreas() {
    return _availableAreas.where((area) => area.isActive).toList();
  }
}

/// Result of service area check
class ServiceAreaResult {
  final bool isAvailable;
  final ServiceArea? currentArea;
  final ServiceArea? nearestArea;
  final double? distanceKm;
  final String? message;

  ServiceAreaResult._({
    required this.isAvailable,
    this.currentArea,
    this.nearestArea,
    this.distanceKm,
    this.message,
  });

  factory ServiceAreaResult.available(ServiceArea area) {
    return ServiceAreaResult._(
      isAvailable: true,
      currentArea: area,
    );
  }

  factory ServiceAreaResult.unavailable({
    required ServiceArea nearestArea,
    required double distanceKm,
  }) {
    return ServiceAreaResult._(
      isAvailable: false,
      nearestArea: nearestArea,
      distanceKm: distanceKm,
      message: 'Service not available in your area',
    );
  }
}