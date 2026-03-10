import 'dart:convert';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class LocationModel {
  final double latitude;
  final double longitude;
  final String address;
  final String city;
  final String country;
  final String? street;
  final String? postalCode;
  final DateTime timestamp;

  LocationModel({
    required this.latitude,
    required this.longitude,
    required this.address,
    required this.city,
    required this.country,
    this.street,
    this.postalCode,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  // For display - SHORT version (used in app bar)
  String get shortAddress => street ?? city;
  
  // For display - FULL version (used in checkout, details)
  String get fullAddress {
    final parts = <String>[];
    
    if (street != null && street!.isNotEmpty) {
      parts.add(street!);
    } else if (address.isNotEmpty && address != city) {
      parts.add(address);
    }
    
    if (city.isNotEmpty) {
      parts.add(city);
    }
    
    return parts.join(', ');
  }

  // Convert to LatLng for Google Maps
  LatLng get toLatLng => LatLng(latitude, longitude);

  // Check if location is recent (within 30 minutes)
  bool get isRecent {
    final now = DateTime.now();
    final diff = now.difference(timestamp);
    return diff.inMinutes < 30;
  }

  // Check if location is valid (not 0,0)
  bool get isValid => latitude != 0.0 && longitude != 0.0;

  // JSON serialization
  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'address': address,
    'city': city,
    'country': country,
    'street': street,
    'postalCode': postalCode,
    'timestamp': timestamp.toIso8601String(),
  };

  factory LocationModel.fromJson(Map<String, dynamic> json) => LocationModel(
    latitude: json['latitude']?.toDouble() ?? 0.0,
    longitude: json['longitude']?.toDouble() ?? 0.0,
    address: json['address'] ?? '',
    city: json['city'] ?? '',
    country: json['country'] ?? '',
    street: json['street'],
    postalCode: json['postalCode'],
    timestamp: json['timestamp'] != null 
        ? DateTime.parse(json['timestamp'])
        : DateTime.now(),
  );

  String toJsonString() => jsonEncode(toJson());

  factory LocationModel.fromJsonString(String source) =>
      LocationModel.fromJson(jsonDecode(source));

  // Create from LatLng
  factory LocationModel.fromLatLng({
    required LatLng position,
    required String address,
    required String city,
    required String country,
    String? street,
    String? postalCode,
  }) {
    return LocationModel(
      latitude: position.latitude,
      longitude: position.longitude,
      address: address,
      city: city,
      country: country,
      street: street,
      postalCode: postalCode,
    );
  }

  LocationModel copyWith({
    double? latitude,
    double? longitude,
    String? address,
    String? city,
    String? country,
    String? street,
    String? postalCode,
    DateTime? timestamp,
  }) {
    return LocationModel(
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      address: address ?? this.address,
      city: city ?? this.city,
      country: country ?? this.country,
      street: street ?? this.street,
      postalCode: postalCode ?? this.postalCode,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  // ✅ UPDATED: Show full address by default
  @override
  String toString() => fullAddress;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LocationModel &&
        other.latitude == latitude &&
        other.longitude == longitude;
  }

  @override
  int get hashCode => latitude.hashCode ^ longitude.hashCode;
}