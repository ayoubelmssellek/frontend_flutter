import 'dart:convert';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/place_prediction_model.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

import '../../config/google_maps_config.dart';

class GooglePlacesService {
  static const String _placesBaseUrl = 'https://maps.googleapis.com/maps/api/place';
  static const String _geocodingBaseUrl = 'https://maps.googleapis.com/maps/api/geocode';

  // Autocomplete search
  Future<List<PlacePrediction>> searchPlaces(String query) async {
    if (query.isEmpty) return [];

    try {
      final url = Uri.parse(
        '$_placesBaseUrl/autocomplete/json?input=$query&key=${GoogleMapsConfig.apiKey}&language=ar',
      );

      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'OK') {
          final predictions = data['predictions'] as List;
          return predictions
              .map((json) => PlacePrediction.fromJson(json))
              .toList();
        }
      }
      return [];
    } catch (e) {
      if (kDebugMode) print('❌ Places search error: $e');
      return [];
    }
  }

  // Get place details by place ID
  Future<LocationModel?> getPlaceDetails(String placeId) async {
    try {
      final url = Uri.parse(
        '$_placesBaseUrl/details/json?place_id=$placeId&key=${GoogleMapsConfig.apiKey}&language=ar',
      );

      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'OK') {
          final result = data['result'];
          final geometry = result['geometry'];
          final location = geometry['location'];
          
          final addressComponents = result['address_components'] as List;
          
          String? city;
          String? country;
          String? street;
          String? postalCode;
          
          for (var component in addressComponents) {
            final types = component['types'] as List;
            if (types.contains('locality')) {
              city = component['long_name'];
            } else if (types.contains('country')) {
              country = component['long_name'];
            } else if (types.contains('route')) {
              street = component['long_name'];
            } else if (types.contains('postal_code')) {
              postalCode = component['long_name'];
            }
          }

          return LocationModel(
            latitude: location['lat'],
            longitude: location['lng'],
            address: result['formatted_address'] ?? '',
            city: city ?? 'Dakhla',
            country: country ?? 'Morocco',
            street: street,
            postalCode: postalCode,
          );
        }
      }
      return null;
    } catch (e) {
      if (kDebugMode) print('❌ Place details error: $e');
      return null;
    }
  }

  // Reverse geocode (coordinates to address)
  Future<LocationModel?> reverseGeocode(double lat, double lng) async {
    try {
      final url = Uri.parse(
        '$_geocodingBaseUrl/json?latlng=$lat,$lng&key=${GoogleMapsConfig.apiKey}&language=ar',
      );

      final response = await http.get(url);
          // ✅ Add this to see exact API response
    if (kDebugMode) print('🌍 Geocoding response: ${response.body}');


      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['status'] == 'OK' && data['results'].isNotEmpty) {
          final result = data['results'][0];
          final addressComponents = result['address_components'] as List;
          
          String? city;
          String? country;
          String? street;
          String? postalCode;
          
          for (var component in addressComponents) {
            final types = component['types'] as List;
            if (types.contains('locality')) {
              city = component['long_name'];
            } else if (types.contains('country')) {
              country = component['long_name'];
            } else if (types.contains('route')) {
              street = component['long_name'];
            } else if (types.contains('postal_code')) {
              postalCode = component['long_name'];
            }
          }

          return LocationModel(
            latitude: lat,
            longitude: lng,
            address: result['formatted_address'] ?? '',
            city: city ?? 'Dakhla',
            country: country ?? 'Morocco',
            street: street,
            postalCode: postalCode,
          );
        }
      }
      return null;
    } catch (e) {
      if (kDebugMode) print('❌ Reverse geocode error: $e');
      return null;
    }
  }
}