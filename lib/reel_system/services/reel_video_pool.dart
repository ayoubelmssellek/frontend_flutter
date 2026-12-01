import 'package:video_player/video_player.dart';

import '../models/meal_reel.dart';

/// Keeps nearby reel videos initialized so vertical/horizontal swipes
/// do not flash a black screen while the next clip buffers.
class ReelVideoPool {
  final Map<String, VideoPlayerController> _controllers = {};
  final Map<String, Future<VideoPlayerController>> _inflight = {};

  String keyFor(MealReel reel) => reel.hlsUrl?.trim().isNotEmpty == true
      ? reel.hlsUrl!.trim()
      : reel.videoUrl.trim();

  VideoPlayerController? peek(MealReel reel) {
    final key = keyFor(reel);
    if (key.isEmpty) return null;
    return _controllers[key];
  }

  Future<VideoPlayerController?> obtain(MealReel reel) {
    final key = keyFor(reel);
    if (key.isEmpty) return Future.value(null);

    final existing = _controllers[key];
    if (existing != null) {
      if (_usable(existing)) return Future.value(existing);
      _controllers.remove(key);
    }

    final pending = _inflight[key];
    if (pending != null) return pending;

    final future = _create(key);
    _inflight[key] = future;
    return future.whenComplete(() => _inflight.remove(key));
  }

  Future<void> prefetch(Iterable<MealReel> reels) async {
    final unique = <String, MealReel>{};
    for (final reel in reels) {
      final key = keyFor(reel);
      if (key.isEmpty) continue;
      unique[key] = reel;
    }
    await Future.wait(unique.values.map(obtain));
  }

  /// Instagram adjacent preload: finish the clip the user will see, then start the next one.
  Future<void> warmInOrder(Iterable<MealReel> ordered) async {
    final list = ordered.toList();
    if (list.isEmpty) return;
    try {
      await obtain(list.first);
    } catch (_) {}
    if (list.length < 2) return;
    try {
      await obtain(list[1]);
    } catch (_) {}
  }

  /// Stop every clip. Used when the user leaves the reel screen.
  void pauseAll() {
    for (final controller in _controllers.values) {
      if (!_usable(controller) || !controller.value.isInitialized) continue;
      controller.pause();
      controller.setVolume(0);
    }
  }

  /// Pause clips that scrolled away. Do not dispose them: the page you
  /// swipe back to still holds that controller.
  void retainOnly(Iterable<MealReel> keep) {
    final keepKeys = keep.map(keyFor).where((k) => k.isNotEmpty).toSet();
    for (final entry in _controllers.entries) {
      if (keepKeys.contains(entry.key)) continue;
      final controller = entry.value;
      if (!_usable(controller) || !controller.value.isInitialized) continue;
      if (controller.value.isPlaying) controller.pause();
    }
  }

  bool _usable(VideoPlayerController controller) {
    try {
      controller.value;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<VideoPlayerController> _create(String url) async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.setVolume(1);
      _controllers[url] = controller;
      return controller;
    } catch (_) {
      await controller.dispose();
      rethrow;
    }
  }

  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _controllers.clear();
    _inflight.clear();
  }
}
