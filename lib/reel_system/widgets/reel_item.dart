import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import 'package:food_app/core/image_helper.dart';
import 'package:food_app/pages/cart/cart_checkout_nav.dart';
import 'package:food_app/providers/cart/cart_provider.dart';

import '../models/meal_reel.dart';
import '../services/reel_session.dart';
import '../services/reel_video_pool.dart';
import 'reel_glass.dart';
import 'reel_items_sheet.dart';

/// Where a ±5s skip lands. Stays at 0 at the start, and stops just
/// before the end so a looping clip does not jump back to the start.
Duration reelSeekTarget({
  required Duration position,
  required Duration duration,
  required Duration delta,
}) {
  if (duration <= Duration.zero) return Duration.zero;
  var next = position + delta;
  if (next < Duration.zero) next = Duration.zero;
  final max = duration - const Duration(milliseconds: 200);
  if (max > Duration.zero && next > max) return max;
  if (next > duration) return duration;
  return next;
}

class ReelItem extends StatefulWidget {
  const ReelItem({
    super.key,
    required this.reel,
    required this.isActive,
    required this.videoPool,
    required this.onLikeToggle,
    required this.onTrackView,
    required this.onComment,
    required this.onShare,
    required this.onOpenMenu,
    required this.onAddToCart,
    this.onAddSelected,
    this.segmentCount = 1,
    this.segmentIndex = 0,
    this.onBack,
  });

  final MealReel reel;
  final bool isActive;
  final ReelVideoPool videoPool;
  final ValueChanged<MealReel> onLikeToggle;
  final ValueChanged<int> onTrackView;
  final VoidCallback onComment;
  final VoidCallback onShare;
  final VoidCallback onOpenMenu;
  final VoidCallback onAddToCart;
  final Future<void> Function(Set<int> indexes)? onAddSelected;
  final int segmentCount;
  final int segmentIndex;
  final VoidCallback? onBack;

  @override
  State<ReelItem> createState() => _ReelItemState();
}

class _ReelItemState extends State<ReelItem> {
  VideoPlayerController? _controller;
  Timer? _watchTimer;
  int _watchSeconds = 0;
  bool _tracked = false;
  bool _loading = true;
  bool _muted = false;
  bool _inTree = true;
  bool _showPlayIcon = false;
  DateTime? _lastTapAt;
  Offset? _tapPosition;
  Timer? _singleTapTimer;
  int? _seekHint;
  Timer? _seekHintTimer;
  int _queuedSeekMs = 0;
  bool _seekBusy = false;

  @override
  void initState() {
    super.initState();
    ReelSession.instance.audible.addListener(_onAudibleChanged);
    _attachController();
  }

  @override
  void activate() {
    super.activate();
    _inTree = true;
    if (!_controllerUsable) {
      _attachController();
      return;
    }
    _updatePlayState();
  }

  bool get _controllerUsable {
    final controller = _controller;
    if (controller == null) return false;
    try {
      controller.value;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void deactivate() {
    _inTree = false;
    _cancelTapTimers();
    _stopWatchTicker();
    _pauseController();
    super.deactivate();
  }

  void _onAudibleChanged() {
    if (!_inTree || !mounted) return;
    if (!ReelSession.instance.audible.value) {
      _pauseController();
      _stopWatchTicker();
      return;
    }
    _updatePlayState();
  }

  void _pauseController() {
    if (!_controllerUsable) return;
    final controller = _controller!;
    if (!controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      controller.pause();
    }
  }

  @override
  void didUpdateWidget(covariant ReelItem oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.reel.id != widget.reel.id) {
      _watchSeconds = 0;
      _tracked = false;
      _showPlayIcon = false;
      _cancelTapTimers();
      _attachController();
      return;
    }

    if (oldWidget.isActive != widget.isActive) {
      if (!widget.isActive) _cancelTapTimers();
      _updatePlayState();
    }
  }

  void _cancelTapTimers() {
    _singleTapTimer?.cancel();
    _singleTapTimer = null;
    _seekHintTimer?.cancel();
    _seekHintTimer = null;
    _seekHint = null;
    _queuedSeekMs = 0;
  }

  Future<void> _attachController() async {
    if (_inTree && mounted) setState(() => _loading = true);
    try {
      final controller = await widget.videoPool.obtain(widget.reel);
      if (!_inTree || !mounted) return;
      _controller = controller;
      _loading = controller == null || !controller.value.isInitialized;
      controller?.addListener(_onVideoTick);
      _updatePlayState();
      if (_inTree && mounted) setState(() {});
    } catch (_) {
      if (!_inTree || !mounted) return;
      setState(() {
        _controller = null;
        _loading = false;
      });
    }
  }

  void _onVideoTick() {
    if (!_inTree || !mounted) return;
    setState(() {});
  }

  void _updatePlayState() {
    if (!_inTree || !_controllerUsable) return;
    final controller = _controller!;
    if (!controller.value.isInitialized) return;

    if (widget.isActive && ReelSession.instance.audible.value) {
      controller.setVolume(_muted ? 0 : 1);
      if (!_showPlayIcon) {
        controller.play();
        _startWatchTicker();
      }
    } else {
      controller.pause();
      controller.seekTo(Duration.zero);
      _stopWatchTicker();
      _showPlayIcon = false;
    }
    if (_inTree && mounted) setState(() {});
  }

  void _startWatchTicker() {
    _watchTimer?.cancel();
    _watchTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _watchSeconds++;
      if (!_tracked && _watchSeconds >= 2) {
        _tracked = true;
        widget.onTrackView(_watchSeconds);
      }
    });
  }

  void _stopWatchTicker() {
    _watchTimer?.cancel();
    _watchTimer = null;
  }

  void _togglePlay() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      controller.pause();
      _stopWatchTicker();
      setState(() => _showPlayIcon = true);
    } else {
      controller.play();
      _startWatchTicker();
      setState(() => _showPlayIcon = false);
    }
  }

  void _handleTapDown(TapDownDetails details) {
    _tapPosition = details.localPosition;
  }

  void _handleTap() {
    final now = DateTime.now();
    final last = _lastTapAt;
    final pos = _tapPosition;
    _lastTapAt = now;
    if (last != null && now.difference(last) < kDoubleTapTimeout) {
      _singleTapTimer?.cancel();
      _singleTapTimer = null;
      _onDoubleTap(pos);
      return;
    }
    _singleTapTimer?.cancel();
    _singleTapTimer = Timer(kDoubleTapTimeout, () {
      if (!_inTree || !mounted || !widget.isActive) return;
      _togglePlay();
    });
  }

  void _onDoubleTap(Offset? pos) {
    final width = context.size?.width ?? MediaQuery.sizeOf(context).width;
    final dx = pos?.dx ?? width / 2;
    if (dx < width * 0.35) {
      unawaited(_seekBy(-5));
      return;
    }
    if (dx > width * 0.65) {
      unawaited(_seekBy(5));
      return;
    }
    _likeWithPop();
  }

  bool get _canSeek {
    final controller = _controller;
    return widget.isActive &&
        _controllerUsable &&
        controller != null &&
        controller.value.isInitialized &&
        controller.value.duration > Duration.zero;
  }

  Future<void> _seekBy(int seconds) async {
    if (!_inTree || !mounted || !widget.isActive) return;
    if (seconds != 0) {
      if (!_canSeek) return;
      _queuedSeekMs += seconds * 1000;
      _flashSeek(seconds < 0 ? -5 : 5);
    }
    if (_seekBusy) return;
    _seekBusy = true;
    try {
      while (_queuedSeekMs != 0) {
        if (!_inTree || !mounted || !widget.isActive) {
          _queuedSeekMs = 0;
          break;
        }
        final deltaMs = _queuedSeekMs;
        _queuedSeekMs = 0;
        final applied = await _applySeek(Duration(milliseconds: deltaMs));
        if (!applied) break;
      }
    } finally {
      _seekBusy = false;
    }
    if (_queuedSeekMs != 0 && _inTree && mounted && widget.isActive) {
      unawaited(_seekBy(0));
    }
  }

  Future<bool> _applySeek(Duration delta) async {
    final controller = _controller;
    if (!_canSeek || controller == null) return false;
    final next = reelSeekTarget(
      position: controller.value.position,
      duration: controller.value.duration,
      delta: delta,
    );
    try {
      await controller.seekTo(next);
    } catch (_) {
      return false;
    }
    if (!_inTree || !mounted || !widget.isActive) {
      try {
        await controller.seekTo(Duration.zero);
      } catch (_) {}
      return false;
    }
    return true;
  }

  void _flashSeek(int seconds) {
    if (!_inTree || !mounted) return;
    HapticFeedback.lightImpact();
    _seekHintTimer?.cancel();
    setState(() => _seekHint = seconds);
    _seekHintTimer = Timer(const Duration(milliseconds: 650), () {
      if (!_inTree || !mounted) return;
      setState(() => _seekHint = null);
    });
  }

  void _likeWithPop() {
    widget.onLikeToggle(widget.reel);
    HapticFeedback.lightImpact();
  }

  void _toggleMute() {
    final controller = _controller;
    if (controller == null) return;
    setState(() {
      _muted = !_muted;
      controller.setVolume(_muted ? 0 : 1);
    });
  }

  @override
  void dispose() {
    _inTree = false;
    _cancelTapTimers();
    _controller?.removeListener(_onVideoTick);
    ReelSession.instance.audible.removeListener(_onAudibleChanged);
    _stopWatchTicker();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _handleTapDown,
      onTap: _handleTap,
      behavior: HitTestBehavior.opaque,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildVideoBackground(),
          const _Scrims(),
          if (widget.segmentCount > 1)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 12, 0),
                  child: _SegmentBars(
                    count: widget.segmentCount,
                    current: widget.segmentIndex,
                    progress: _progress,
                  ),
                ),
              ),
            ),
          _TopChrome(
            onBack: widget.onBack,
            muted: _muted,
            onToggleMute: _toggleMute,
          ),
          // Physical right, like TikTok / Reels — not flipped in Arabic.
          Positioned(
            right: 10,
            bottom: MediaQuery.sizeOf(context).height * 0.28,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: _RightRail(
                liked: widget.reel.isLiked,
                onLike: _likeWithPop,
                onShare: widget.onShare,
              ),
            ),
          ),
          // Right edge lines up with the like / share icons (right: 10).
          Positioned(
            left: 90,
            right: 10,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _StoreRow(
                        reel: widget.reel,
                        onOpenStore: widget.onOpenMenu,
                      ),
                      const SizedBox(height: 10),
                      _ProductBar(
                        reel: widget.reel,
                        onAdd: widget.onAddToCart,
                        onAddSelected: widget.onAddSelected,
                      ),
                      if (_progress > 0) ...[
                        const SizedBox(height: 8),
                        _ThinProgress(progress: _progress),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_showPlayIcon)
            const Center(
              child: Icon(
                Icons.play_circle_fill_rounded,
                size: 78,
                color: Colors.white70,
              ),
            ),
          if (_seekHint != null)
            _SeekHint(
              seconds: _seekHint!,
              alignLeft: _seekHint! < 0,
            ),
        ],
      ),
    );
  }

  double get _progress {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return 0;
    final total = controller.value.duration.inMilliseconds;
    if (total <= 0) return 0;
    return (controller.value.position.inMilliseconds / total).clamp(0.0, 1.0);
  }

  Widget _buildVideoBackground() {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;
    final thumb = widget.reel.thumbnailUrl.trim();

    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumb.isNotEmpty)
          ImageFiltered(
            imageFilter: _loading && !ready
                ? ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14)
                : ui.ImageFilter.blur(sigmaX: 0.01, sigmaY: 0.01),
            child: Image.network(
              thumb,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black),
            ),
          )
        else
          const ColoredBox(color: Colors.black),
        if (ready && widget.isActive)
          FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          ),
        if (_loading && !ready)
          const Center(
            child: SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white54,
              ),
            ),
          ),
      ],
    );
  }
}

class _SeekHint extends StatelessWidget {
  const _SeekHint({
    required this.seconds,
    required this.alignLeft,
  });

  final int seconds;
  final bool alignLeft;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: alignLeft ? const Alignment(-0.72, 0) : const Alignment(0.72, 0),
        child: ReelGlassCircle(
          size: 64,
          child: Icon(
            seconds < 0 ? Icons.replay_5_rounded : Icons.forward_5_rounded,
            color: Colors.white,
            size: 32,
          ),
        ),
      ),
    );
  }
}

class _Scrims extends StatelessWidget {
  const _Scrims();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0, 0.14, 0.55, 0.78, 1],
            colors: [
              Color(0x99000000),
              Color(0x00000000),
              Color(0x00000000),
              Color(0x66000000),
              Color(0xE6000000),
            ],
          ),
        ),
        child: SizedBox.expand(),
      ),
    );
  }
}

class _SegmentBars extends StatelessWidget {
  const _SegmentBars({
    required this.count,
    required this.current,
    required this.progress,
  });

  final int count;
  final int current;
  final double progress;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: i < current
                    ? 1
                    : i == current
                        ? progress
                        : 0,
                minHeight: 2.5,
                backgroundColor: Colors.white24,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TopChrome extends ConsumerWidget {
  const _TopChrome({
    required this.onBack,
    required this.muted,
    required this.onToggleMute,
  });

  final VoidCallback? onBack;
  final bool muted;
  final VoidCallback onToggleMute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartServiceProvider).totalItems;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 0),
          child: Row(
            children: [
              if (onBack != null)
                ReelGlassCircle(
                  onTap: onBack,
                  child: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              const Spacer(),
              ReelGlassCircle(
                onTap: () => openCartCheckoutOrWeighableRequest(context, ref),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(
                      Icons.shopping_cart_outlined,
                      color: Colors.white,
                      size: 20,
                    ),
                    if (count > 0)
                      PositionedDirectional(
                        end: -8,
                        top: -8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            count > 9 ? '9+' : '$count',
                            style: const TextStyle(
                              color: Colors.black,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ReelGlassCircle(
                onTap: onToggleMute,
                child: Icon(
                  muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RightRail extends StatelessWidget {
  const _RightRail({
    required this.liked,
    required this.onLike,
    required this.onShare,
  });

  final bool liked;
  final VoidCallback onLike;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ReelGlassCircle(
          onTap: onLike,
          child: Icon(
            liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: liked ? const Color(0xFFFF2D55) : Colors.white,
            size: 22,
          ),
        ),
        const SizedBox(height: 14),
        ReelGlassCircle(
          onTap: onShare,
          child: const Icon(
            Icons.ios_share_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
      ],
    );
  }
}

class _StoreRow extends StatelessWidget {
  const _StoreRow({required this.reel, required this.onOpenStore});

  final MealReel reel;
  final VoidCallback onOpenStore;

  @override
  Widget build(BuildContext context) {
    final rating =
        reel.mealRating > 0 ? reel.mealRating.toStringAsFixed(1) : null;
    final distance = reel.distanceLabel.trim();
    final meta = <String>[
      if (rating != null) rating,
      if (distance.isNotEmpty) distance,
    ].join(' · ');

    return GestureDetector(
      onTap: onOpenStore,
      behavior: HitTestBehavior.opaque,
      child: Row(
        children: [
          _StoreAvatar(name: reel.restaurantName, url: reel.restaurantLogo),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  reel.restaurantName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
                  ),
                ),
                if (meta.isNotEmpty)
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xE6FFFFFF),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StoreAvatar extends StatelessWidget {
  const _StoreAvatar({required this.name, required this.url});

  final String name;
  final String url;

  @override
  Widget build(BuildContext context) {
    final resolved = url.trim().isEmpty ? '' : ImageHelper.getImageUrl(url);
    return CircleAvatar(
      radius: 14,
      backgroundColor: Colors.white24,
      backgroundImage:
          resolved.isNotEmpty ? NetworkImage(resolved) : null,
      child: resolved.isEmpty
          ? Text(
              name.trim().isNotEmpty ? String.fromCharCode(name.runes.first) : '?',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: 12,
              ),
            )
          : null,
    );
  }
}

class _ProductBar extends ConsumerWidget {
  const _ProductBar({
    required this.reel,
    required this.onAdd,
    this.onAddSelected,
  });

  final MealReel reel;
  final VoidCallback onAdd;
  final Future<void> Function(Set<int> indexes)? onAddSelected;

  String _cartKey(ReelLinkedItem item) {
    final shopId = reel.restaurantId.toString();
    if (item.isPack) return 'pack_${item.id}_$shopId';
    return '${item.id}_$shopId';
  }

  Future<void> _openItemsSheet(BuildContext context) async {
    final addable = reel.items.where((item) => item.canAddToCart).toList();
    final picked = await showReelItemsSheet(
      context: context,
      reel: reel,
      items: addable.isNotEmpty ? addable : reel.items,
    );
    if (picked != null && picked.isNotEmpty) {
      await onAddSelected?.call(picked);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartServiceProvider);
    final open = reel.isStoreOpen;
    final items = reel.items;
    final multi = items.length > 1;
    final addable = items.where((item) => item.canAddToCart).toList();
    final closedLabel = reel.openingTime != null && reel.openingTime!.isNotEmpty
        ? 'reels.closed_opens_at'.tr(
            namedArgs: {'time': reel.openingTime!},
          )
        : 'common.closed_now'.tr();

    if (multi) {
      return ReelGlassSurface(
        borderRadius: BorderRadius.circular(22),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                open
                    ? 'reels.products_count'.tr(
                        namedArgs: {'count': '${items.length}'},
                      )
                    : closedLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: open ? Colors.white : const Color(0xFFBDBDBD),
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _SolidChip(
              label: open
                  ? 'reels.view_and_add'.tr()
                  : 'common.closed_now'.tr(),
              enabled: open,
              onTap: open ? () => unawaited(_openItemsSheet(context)) : onAdd,
            ),
          ],
        ),
      );
    }

    final item = addable.isNotEmpty
        ? addable.first
        : (items.isNotEmpty ? items.first : null);
    final name = item?.name.isNotEmpty == true
        ? item!.name
        : (reel.mealName.isNotEmpty ? reel.mealName : reel.restaurantName);
    final imageUrl = (item?.image.isNotEmpty == true
            ? item!.image
            : (reel.productImage.isNotEmpty
                ? reel.productImage
                : reel.thumbnailUrl))
        .trim();
    final price = item?.isVariablePrice == true
        ? 'reels.price_in_store'.tr()
        : '${(item?.price ?? reel.mealPrice).round()} DH';
    final inCart = item != null &&
        (item.isPack
            ? cart.getPackQuantity('${item.id}', '${reel.restaurantId}') > 0
            : cart.isProductInCart('${item.id}', '${reel.restaurantId}'));

    return ReelGlassSurface(
      borderRadius: BorderRadius.circular(22),
      padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 8),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: 52,
              height: 52,
              child: imageUrl.isEmpty
                  ? ColoredBox(
                      color: Colors.white.withValues(alpha: 0.18),
                      child: const Icon(
                        Icons.fastfood_rounded,
                        color: Colors.white70,
                        size: 22,
                      ),
                    )
                  : Image.network(
                      ImageHelper.getImageUrl(imageUrl),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => ColoredBox(
                        color: Colors.white.withValues(alpha: 0.18),
                        child: const Icon(
                          Icons.fastfood_rounded,
                          color: Colors.white70,
                          size: 22,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  open ? price : closedLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: open ? Colors.white : const Color(0xFFBDBDBD),
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (!open)
            _SolidChip(
              label: 'common.closed_now'.tr(),
              enabled: false,
              onTap: onAdd,
            )
          else if (inCart)
            _InCartStepper(
              quantity: item.isPack
                  ? cart.getPackQuantity(
                      '${item.id}',
                      '${reel.restaurantId}',
                    )
                  : cart.getItemQuantity(
                      '${item.id}',
                      '${reel.restaurantId}',
                    ),
              onMinus: () {
                unawaited(cart.decreaseQuantity(_cartKey(item)));
              },
              onPlus: () {
                unawaited(cart.increaseQuantity(_cartKey(item)));
              },
            )
          else
            _SolidChip(
              label: 'reels.add_to_cart'.tr(),
              onTap: onAdd,
            ),
        ],
      ),
    );
  }
}

class _SolidChip extends StatelessWidget {
  const _SolidChip({
    required this.label,
    required this.onTap,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? Colors.white : const Color(0xFF8A8A8A),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Text(
            label,
            style: TextStyle(
              color: enabled ? Colors.black : Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _InCartStepper extends StatelessWidget {
  const _InCartStepper({
    required this.quantity,
    required this.onMinus,
    required this.onPlus,
  });

  final int quantity;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: onMinus,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_rounded, color: Colors.black, size: 18),
          ),
          Text(
            '$quantity',
            style: const TextStyle(
              color: Colors.black,
              fontWeight: FontWeight.w800,
            ),
          ),
          IconButton(
            onPressed: onPlus,
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_rounded, color: Colors.black, size: 18),
          ),
        ],
      ),
    );
  }
}

class _ThinProgress extends StatelessWidget {
  const _ThinProgress({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: LinearProgressIndicator(
        value: progress,
        minHeight: 2,
        backgroundColor: Colors.white24,
        color: Colors.white,
      ),
    );
  }
}
