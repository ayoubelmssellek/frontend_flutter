import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';

import '../models/meal_reel.dart';
import '../models/reel_feed_state.dart';
import '../models/reel_restaurant_group.dart';

class ReelRepository {
  Future<ReelFeedState> fetchReels({String? cursor, int perPage = 10}) async {
    await ApiClient.setAuthHeader();

    final response = await ApiClient.dio.get(
      '/reels',
      queryParameters: {
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        'per_page': perPage,
      },
      options: Options(
        // Feed is public; auth is optional for is_liked.
        extra: const {'skip_auth_refresh': false},
      ),
    );

    final body = response.data as Map<String, dynamic>? ?? const {};
    final data = body['data'] as Map<String, dynamic>? ?? const {};
    final rawGroups = (data['groups'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    final groups = rawGroups.map(_groupFromJson).toList();

    return ReelFeedState(
      groups: groups,
      nextCursor: data['next_cursor']?.toString(),
      hasMore: data['has_more'] == true,
      isLoading: false,
      sourceLabel: (data['source'] as String?) ?? 'UNIQQUE',
      infoMessage: groups.isEmpty ? 'No reels published yet' : null,
    );
  }

  Future<bool> toggleLike(int reelId) async {
    await ApiClient.setAuthHeader();
    final response = await ApiClient.dio.post('/reels/$reelId/like');
    final body = response.data as Map<String, dynamic>? ?? const {};
    final data = body['data'] as Map<String, dynamic>? ?? const {};
    return data['liked'] == true;
  }

  Future<void> trackView(int reelId, int watchSeconds) async {
    await ApiClient.setAuthHeader();
    await ApiClient.dio.post(
      '/reels/$reelId/view',
      data: {'watch_seconds': watchSeconds},
    );
  }

  ReelRestaurantGroup _groupFromJson(Map<String, dynamic> json) {
    final meals = (json['meals'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .map(MealReel.fromJson)
        .toList();

    return ReelRestaurantGroup(
      restaurantId: (json['restaurant_id'] as num?)?.toInt() ?? 0,
      restaurantName: (json['restaurant_name'] as String?) ?? '',
      restaurantLogo: (json['restaurant_logo'] as String?) ?? '',
      distanceLabel: (json['distance_label'] as String?) ?? '',
      meals: meals,
    );
  }
}
