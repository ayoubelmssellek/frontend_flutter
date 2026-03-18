// lib/repositories/feature_flags_repository.dart
//
// Fetches feature flags from GET /app-feature-flags (public endpoint).
// Returns AppFeatureFlags.defaults() on any error so the app stays functional.

import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/models/app_feature_flags_model.dart';

class FeatureFlagsRepository {
  Future<AppFeatureFlags> getFlags() async {
    try {
      final res = await ApiClient.dio.get('/app-feature-flags');

      if (res.statusCode == 200 && res.data is Map) {
        return AppFeatureFlags.fromJson(
          Map<String, dynamic>.from(res.data as Map),
        );
      }

      return AppFeatureFlags.defaults();
    } on DioException {
      return AppFeatureFlags.defaults();
    } on SocketException {
      return AppFeatureFlags.defaults();
    } catch (_) {
      return AppFeatureFlags.defaults();
    }
  }
}
