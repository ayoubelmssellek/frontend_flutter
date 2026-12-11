import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'package:food_app/config/google_maps_config.dart';
import 'package:food_app/services/location/location_permission_handler.dart';

/// Result of a navigation attempt
enum NavigationResult {
  success,
  permissionDenied,
  locationFailed,
  geocodeFailed,
  launchFailed,
}

class MapsNavigationService {
  static final MapsNavigationService _instance =
      MapsNavigationService._internal();
  factory MapsNavigationService() => _instance;
  MapsNavigationService._internal();

  final LocationPermissionHandler _permissionHandler =
      LocationPermissionHandler();

  // ─── Get current GPS location ──────────────────────────────────────────────
  Future<Position?> getCurrentLocation(BuildContext context) async {
    final result = await _permissionHandler.requestLocationAccess(context);

    if (result != LocationPermissionResult.granted) {
      return null;
    }

    try {
      return await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
    } catch (_) {
      return null;
    }
  }

  // ─── Build Google Maps directions URL ──────────────────────────────────────
  String buildDirectionsUrl({
    required double originLat,
    required double originLng,
    required double destLat,
    required double destLng,
  }) {
    return 'https://www.google.com/maps/dir/?api=1'
        '&origin=$originLat,$originLng'
        '&destination=$destLat,$destLng'
        '&travelmode=driving';
  }

  // ─── Geocode an address string to lat/lng ──────────────────────────────────
  Future<({double lat, double lng})?> geocodeAddress(String address) async {
    try {
      final url = Uri.parse(
        'https://maps.googleapis.com/maps/api/geocode/json'
        '?address=${Uri.encodeComponent(address)}'
        '&key=${GoogleMapsConfig.apiKey}',
      );
      final response = await http.get(
        url,
        headers: GoogleMapsConfig.httpHeaders,
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['status'] == 'OK') {
          final results = data['results'] as List;
          if (results.isNotEmpty) {
            final loc = results[0]['geometry']['location'];
            return (
              lat: (loc['lat'] as num).toDouble(),
              lng: (loc['lng'] as num).toDouble(),
            );
          }
        }
      }
    } catch (_) {}
    return null;
  }

  // ─── Open directions to an address (main entry point) ──────────────────────
  /// Gets current location, resolves destination (uses [destLat]/[destLng] if
  /// provided, otherwise geocodes [destinationAddress]), then launches
  /// Google Maps with driving directions. Returns a [NavigationResult].
  Future<NavigationResult> openDirections({
    required BuildContext context,
    required String destinationAddress,
    double? destLat,
    double? destLng,
  }) async {
    // 1. Get current driver location (handles permission dialogs)
    final position = await getCurrentLocation(context);
    if (!context.mounted) return NavigationResult.locationFailed;

    if (position == null) {
      return NavigationResult.permissionDenied;
    }

    // 2. Use provided coordinates or geocode the address
    double destinationLatitude;
    double destinationLongitude;

    if (destLat != null && destLng != null) {
      destinationLatitude = destLat;
      destinationLongitude = destLng;
    } else {
      final dest = await geocodeAddress(destinationAddress);
      if (dest == null) {
        // Fallback: open address search in Google Maps
        return _launchAddressFallback(destinationAddress);
      }
      destinationLatitude = dest.lat;
      destinationLongitude = dest.lng;
    }

    // 3. Build and launch the directions URL
    final url = buildDirectionsUrl(
      originLat: position.latitude,
      originLng: position.longitude,
      destLat: destinationLatitude,
      destLng: destinationLongitude,
    );

    return _launchUrl(url, destinationAddress);
  }

  // ─── Launch URL with fallback chain ────────────────────────────────────────
  Future<NavigationResult> _launchUrl(
    String url,
    String fallbackAddress,
  ) async {
    final uri = Uri.parse(url);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (launched) return NavigationResult.success;

      // Fallback to browser
      return _launchAddressFallback(fallbackAddress);
    } catch (_) {
      return _launchAddressFallback(fallbackAddress);
    }
  }

  Future<NavigationResult> _launchAddressFallback(String address) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1'
      '&query=${Uri.encodeComponent(address)}',
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
      return NavigationResult.success;
    } catch (_) {
      return NavigationResult.launchFailed;
    }
  }
}
