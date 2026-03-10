import 'package:flutter_dotenv/flutter_dotenv.dart';

class GoogleMapsConfig {
  // ✅ Load API key from environment variable (SECURE)
  static String get apiKey {
    final key = dotenv.env['GOOGLE_MAPS_API_KEY'];
    if (key == null || key.isEmpty) {
      throw Exception('❌ GOOGLE_MAPS_API_KEY not found in .env file');
    }
    return key;
  }
  
  // ✅ REMOVED: No more hardcoded coordinates
  // This will be dynamic based on user's location
  
  // Map display settings
  static const double defaultZoom = 16.0;
  static const double minZoom = 10.0;
  static const double maxZoom = 20.0;
  
  // Location settings
  static const int locationUpdateDistanceFilter = 50; // Update every 50 meters
  static const int locationCacheExpiryMinutes = 30;
  
  // Validate configuration
  static bool get isConfigured => apiKey.isNotEmpty;
}