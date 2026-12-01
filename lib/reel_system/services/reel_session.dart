import 'package:flutter/material.dart';

import '../models/meal_reel.dart';
import '../models/reel_feed_state.dart';
import 'reel_video_pool.dart';

/// Notifies the reel screen when another page covers it, so playback can stop.
final RouteObserver<PageRoute<dynamic>> reelRouteObserver =
    RouteObserver<PageRoute<dynamic>>();

/// Session cache + one video pool, shared by the home row and the full-screen feed.
///
/// Same idea as TikTok / Instagram Reels:
/// - show the last feed instantly (no blank wait on open)
/// - start the first clip before the user opens the player
/// - keep only the current clip and the next one warm
class ReelSession {
  ReelSession._();
  static final ReelSession instance = ReelSession._();

  final ReelVideoPool pool = ReelVideoPool();

  /// False while the reel screen is covered or closed, so audio cannot continue on Home.
  final ValueNotifier<bool> audible = ValueNotifier<bool>(false);

  void stopPlayback() {
    audible.value = false;
    pool.pauseAll();
  }

  ReelFeedState? feed;

  void remember(ReelFeedState state) {
    if (state.groups.isEmpty) return;
    feed = state;
  }

  /// Buffer the first clip fully, then the next one. Do not start every file at once.
  void warm(List<MealReel> ordered) {
    final clips = ordered.where((reel) {
      final url = reel.hlsUrl?.trim().isNotEmpty == true
          ? reel.hlsUrl!.trim()
          : reel.videoUrl.trim();
      return url.isNotEmpty;
    }).take(2);
    // ignore: discarded_futures
    pool.warmInOrder(clips);
  }
}
