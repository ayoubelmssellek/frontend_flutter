import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';
import '../../config/service_areas_config.dart';

class ServiceAreasRepository {
  // ✅ TODO: Replace with your actual API endpoint
  static const String baseUrl = 'https://your-backend-api.com/api';
  
  /// Fetch service areas from backend
  Future<List<ServiceArea>> fetchServiceAreas() async {
    try {
      final url = Uri.parse('$baseUrl/service-areas');
      
      if (kDebugMode) print('📡 [ServiceAreasRepo] Fetching from: $url');
      
      final response = await http.get(
        url,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          // Add auth token if needed:
          // 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 10));

      if (kDebugMode) print('📊 [ServiceAreasRepo] Status: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        
        // ✅ Handle different response formats
        List<dynamic> areasJson;
        
        if (data is List) {
          // Direct array: [{"id": "...", ...}, ...]
          areasJson = data;
        } else if (data['data'] != null) {
          // Wrapped: {"success": true, "data": [...]}
          areasJson = data['data'] as List;
        } else if (data['service_areas'] != null) {
          // Named: {"service_areas": [...]}
          areasJson = data['service_areas'] as List;
        } else {
          throw Exception('Invalid response format');
        }

        final areas = areasJson
            .map((json) => ServiceArea.fromJson(json as Map<String, dynamic>))
            .toList();

        if (kDebugMode) print('✅ [ServiceAreasRepo] Loaded ${areas.length} areas');
        return areas;
      } else {
        throw Exception('Failed to load service areas: ${response.statusCode}');
      }
    } catch (e) {
      if (kDebugMode) print('❌ [ServiceAreasRepo] Error: $e');
      rethrow;
    }
  }

  /// Report user requested service in unavailable area
  Future<void> reportServiceRequest({
    required String cityName,
    required double latitude,
    required double longitude,
    String? userEmail,
  }) async {
    try {
      final url = Uri.parse('$baseUrl/service-requests');
      
      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'city_name': cityName,
          'latitude': latitude,
          'longitude': longitude,
          'user_email': userEmail,
          'timestamp': DateTime.now().toIso8601String(),
        }),
      );

      if (kDebugMode) {
        print('📬 [ServiceAreasRepo] Service request sent: ${response.statusCode}');
      }
    } catch (e) {
      if (kDebugMode) print('❌ [ServiceAreasRepo] Failed to send request: $e');
    }
  }
}