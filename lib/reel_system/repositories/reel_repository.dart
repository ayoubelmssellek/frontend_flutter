import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

import '../models/meal_reel.dart';
import '../models/reel_feed_state.dart';
import '../models/reel_restaurant_group.dart';

class ReelRepository {
  List<ReelRestaurantGroup>? _cachedRemote;
  String _lastSourceLabel = 'Pexels';
  String? _lastInfoMessage;

  Future<ReelFeedState> fetchReels({String? cursor, int perPage = 10}) async {
    final source = await _loadSource();

    final start = int.tryParse(cursor ?? '0') ?? 0;
    final end = (start + perPage).clamp(0, source.length);
    final chunk = source.sublist(start, end);

    return ReelFeedState(
      groups: chunk,
      nextCursor: end < source.length ? end.toString() : null,
      hasMore: end < source.length,
      isLoading: false,
      sourceLabel: _lastSourceLabel,
      infoMessage: _lastInfoMessage,
    );
  }

  Future<bool> toggleLike(int reelId) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return true;
  }

  Future<void> trackView(int reelId, int watchSeconds) async {
    await Future<void>.delayed(const Duration(milliseconds: 80));
  }

  Future<List<ReelRestaurantGroup>> _loadSource() async {
    if (_cachedRemote != null && _cachedRemote!.isNotEmpty) {
      _lastSourceLabel = 'Pexels';
      _lastInfoMessage = 'Live Pexels reels loaded';
      return _cachedRemote!;
    }

    final apiKey = dotenv.env['PEXELS_API_KEY']?.trim() ?? '';
    if (apiKey.isEmpty) {
      _lastSourceLabel = 'Pexels';
      _lastInfoMessage = 'PEXELS_API_KEY missing';
      debugPrint('[REELS] Pexels error: missing API key');
      throw StateError('PEXELS_API_KEY missing in .env');
    }

    final remote = await _fetchPexelsGroups(apiKey);
    if (remote.isNotEmpty) {
      _cachedRemote = remote;
      _lastSourceLabel = 'Pexels';
      _lastInfoMessage = 'Loaded ${remote.length} live groups';
      debugPrint('[REELS] Pexels loaded ${remote.length} groups');
      return remote;
    }

    _lastSourceLabel = 'Pexels';
    _lastInfoMessage = 'Pexels returned no usable videos';
    debugPrint('[REELS] Pexels error: no usable videos');
    throw StateError('Pexels returned no usable videos');
  }

  Future<List<ReelRestaurantGroup>> _fetchPexelsGroups(String apiKey) async {
    final uri = Uri.https('api.pexels.com', '/videos/popular', {
      'per_page': '10',
      'page': '1',
    });

    final response = await http.get(uri, headers: {'Authorization': apiKey});

    if (response.statusCode != 200) {
      throw StateError('Pexels request failed: ${response.statusCode}');
    }

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final videos = (body['videos'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    final reels = <MealReel>[];
    for (var index = 0; index < videos.length; index++) {
      final video = videos[index];
      final videoUrl = _selectVideoUrl(video);
      if (videoUrl == null) {
        continue;
      }

      final meta = _restaurantMeta[index % _restaurantMeta.length];
      reels.add(
        MealReel(
          id: 1000 + index,
          videoUrl: videoUrl,
          hlsUrl: null,
          thumbnailUrl: _selectThumbnail(video),
          previewGifUrl: null,
          duration: (video['duration'] as num?)?.round() ?? 12,
          restaurantId: meta.restaurantId,
          restaurantName: meta.restaurantName,
          restaurantLogo: meta.restaurantLogo,
          mealId: 5000 + index,
          mealName: _mealNames[index % _mealNames.length],
          mealPrice: 8.5 + (index % 5) * 2.25,
          mealDescription: _mealDescriptions[index % _mealDescriptions.length],
          mealCategory: _mealCategories[index % _mealCategories.length],
          mealRating: 4.5 + ((index % 5) * 0.1),
          reviewCount: 350 + (index * 73),
          distanceLabel: meta.distanceLabel,
          views: 10000 + (index * 1850),
          likes: 2400 + (index * 410),
          comments: 120 + (index * 18),
          shares: 60 + (index * 11),
          isLiked: false,
        ),
      );
    }

    if (reels.isEmpty) {
      return const [];
    }

    final groups = <ReelRestaurantGroup>[];
    for (var index = 0; index < reels.length; index += 2) {
      final chunk = reels.skip(index).take(2).toList();
      final first = chunk.first;
      groups.add(
        ReelRestaurantGroup(
          restaurantId: first.restaurantId,
          restaurantName: first.restaurantName,
          restaurantLogo: first.restaurantLogo,
          distanceLabel: first.distanceLabel,
          meals: chunk,
        ),
      );
    }

    return groups;
  }

  String? _selectVideoUrl(Map<String, dynamic> video) {
    final files = (video['video_files'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();

    Map<String, dynamic>? bestHd;
    Map<String, dynamic>? bestAny;
    var bestHdWidth = 0;
    var bestAnyWidth = 0;

    for (final file in files) {
      final quality = (file['quality'] as String? ?? '').toLowerCase();
      final link = file['link'] as String?;
      final width = (file['width'] as num?)?.toInt() ?? 0;
      final isMp4 = (file['file_type'] as String? ?? '').contains('mp4');
      if (!isMp4 || link == null || link.isEmpty) {
        continue;
      }

      if (quality == 'hd' && width > bestHdWidth) {
        bestHd = file;
        bestHdWidth = width;
      }

      if (width > bestAnyWidth) {
        bestAny = file;
        bestAnyWidth = width;
      }
    }

    return (bestHd ?? bestAny)?['link'] as String?;
  }

  String _selectThumbnail(Map<String, dynamic> video) {
    final image = video['image'] as String?;
    if (image != null && image.isNotEmpty) {
      return image;
    }

    final pictures = (video['video_pictures'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final firstPicture = pictures.isEmpty ? null : pictures.first['picture'];
    return firstPicture as String? ??
        'https://images.pexels.com/photos/1640777/pexels-photo-1640777.jpeg?auto=compress&cs=tinysrgb&w=1080';
  }
}

class _RestaurantMeta {
  const _RestaurantMeta({
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantLogo,
    required this.distanceLabel,
  });

  final int restaurantId;
  final String restaurantName;
  final String restaurantLogo;
  final String distanceLabel;
}

const List<_RestaurantMeta> _restaurantMeta = [
  _RestaurantMeta(
    restaurantId: 11,
    restaurantName: 'Nawa Grill',
    restaurantLogo:
        'https://images.unsplash.com/photo-1556740749-887f6717d7e4?w=200',
    distanceLabel: '1.2 km',
  ),
  _RestaurantMeta(
    restaurantId: 22,
    restaurantName: 'Basil Street',
    restaurantLogo:
        'https://images.unsplash.com/photo-1577219491135-ce391730fb2c?w=200',
    distanceLabel: '2.7 km',
  ),
  _RestaurantMeta(
    restaurantId: 33,
    restaurantName: 'Cedar Feast',
    restaurantLogo:
        'https://images.unsplash.com/photo-1517248135467-4c7edcad34c4?w=200',
    distanceLabel: '3.1 km',
  ),
];

const List<String> _mealNames = [
  'Fire Bowl Special',
  'Crispy Chicken Melt',
  'Street Pasta Box',
  'Loaded Burger Stack',
  'Saffron Rice Plate',
  'Pesto Toast Crunch',
];

const List<String> _mealDescriptions = [
  'Fresh cooked, saucy, and built for fast reel playback demos.',
  'Crisp layers, melted cheese, and quick-delivery style plating.',
  'Comfort food visuals with rich sauce and soft lighting.',
  'Bold textures, stacked ingredients, and high-energy presentation.',
];

const List<String> _mealCategories = [
  'Popular',
  'Trending',
  'Chef Choice',
  'New',
];
