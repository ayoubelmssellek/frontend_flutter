import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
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

class _ReelItemState extends State<ReelItem> with SingleTickerProviderStateMixin {
  VideoPlayerController? _controller;
  Timer? _watchTimer;
  int _watchSeconds = 0;
  bool _tracked = false;
  bool _loading = true;
  bool _muted = false;
  bool _inTree = true;
  bool _showPlayIcon = false;
  late final AnimationController _likePop;
  DateTime? _lastTapAt;

  @override
  void initState() {
    super.initState();
    _likePop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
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
      _attachController();
      return;
    }

    if (oldWidget.isActive != widget.isActive) {
      _updatePlayState();
    }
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

  void _handleTap() {
    final now = DateTime.now();
    final last = _lastTapAt;
    _lastTapAt = now;
    if (last != null && now.difference(last) < const Duration(milliseconds: 280)) {
      _likeWithPop();
      return;
    }
    _togglePlay();
  }

  void _likeWithPop() {
    if (!widget.reel.isLiked) {
      widget.onLikeToggle(widget.reel);
    }
    HapticFeedback.lightImpact();
    _likePop.forward(from: 0);
  }

  void _toggleMute() {
    final controller = _controller;
    if (controller == null) return;
    setState(() {
      _muted = !_muted;
      controller.setVolume(_muted ? 0 : 1);
    });
  }

  Future<void> _onMore() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xF21A1A1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.restaurant_outlined, color: Colors.white),
                title: Text(
                  'reels.menu'.tr(),
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () => Navigator.pop(sheetContext, 'menu'),
              ),
              if (widget.reel.items.length > 1)
                ListTile(
                  leading: const Icon(Icons.list_alt_rounded, color: Colors.white),
                  title: Text(
                    'reels.show_items'.tr(
                      namedArgs: {
                        'count': '${widget.reel.items.length - 1}',
                      },
                    ),
                    style: const TextStyle(color: Colors.white),
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'items'),
                ),
            ],
          ),
        );
      },
    );
    if (!mounted) return;
    if (choice == 'menu') {
      widget.onOpenMenu();
    } else if (choice == 'items') {
      final addable =
          widget.reel.items.where((item) => item.canAddToCart).toList();
      final picked = await showReelItemsSheet(
        context: context,
        reel: widget.reel,
        items: addable,
      );
      if (picked != null && picked.isNotEmpty) {
        await widget.onAddSelected?.call(picked);
      }
    }
  }

  @override
  void dispose() {
    _inTree = false;
    _controller?.removeListener(_onVideoTick);
    ReelSession.instance.audible.removeListener(_onAudibleChanged);
    _stopWatchTicker();
    _likePop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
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
          PositionedDirectional(
            end: 10,
            bottom: MediaQuery.sizeOf(context).height * 0.28,
            child: _RightRail(
              liked: widget.reel.isLiked,
              onLike: _likeWithPop,
              onShare: widget.onShare,
              onMore: _onMore,
            ),
          ),
          PositionedDirectional(
            start: 14,
            end: 72,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _BottomCopy(
                      reel: widget.reel,
                      onOpenStore: widget.onOpenMenu,
                    ),
                    const SizedBox(height: 12),
                    _AddCapsule(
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
          if (_showPlayIcon)
            const Center(
              child: Icon(
                Icons.play_circle_fill_rounded,
                size: 78,
                color: Colors.white70,
              ),
            ),
          IgnorePointer(
            child: Center(
              child: ScaleTransition(
                scale: TweenSequence<double>([
                  TweenSequenceItem(
                    tween: Tween(begin: 0.4, end: 1.15)
                        .chain(CurveTween(curve: Curves.easeOutBack)),
                    weight: 60,
                  ),
                  TweenSequenceItem(
                    tween: Tween(begin: 1.15, end: 0.0)
                        .chain(CurveTween(curve: Curves.easeIn)),
                    weight: 40,
                  ),
                ]).animate(_likePop),
                child: FadeTransition(
                  opacity: Tween(begin: 1.0, end: 0.0).animate(
                    CurvedAnimation(
                      parent: _likePop,
                      curve: const Interval(0.55, 1),
                    ),
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 96,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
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
    required this.onMore,
  });

  final bool liked;
  final VoidCallback onLike;
  final VoidCallback onShare;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ReelGlassCircle(
          onTap: onLike,
          child: Icon(
            liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: Colors.white,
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
        const SizedBox(height: 14),
        ReelGlassCircle(
          onTap: onMore,
          child: const Icon(
            Icons.more_horiz_rounded,
            color: Colors.white,
            size: 22,
          ),
        ),
      ],
    );
  }
}

class _BottomCopy extends StatelessWidget {
  const _BottomCopy({required this.reel, required this.onOpenStore});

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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: onOpenStore,
          behavior: HitTestBehavior.opaque,
          child: Row(
            children: [
              _StoreAvatar(name: reel.restaurantName, url: reel.restaurantLogo),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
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
              ),
            ],
          ),
        ),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: 4),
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
        const SizedBox(height: 6),
        Text(
          reel.mealName.isNotEmpty ? reel.mealName : reel.restaurantName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            height: 1.1,
            shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
          ),
        ),
        if (reel.mealDescription.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            reel.mealDescription,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xF2FFFFFF),
              fontSize: 13,
              shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
            ),
          ),
        ],
      ],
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

class _AddCapsule extends ConsumerWidget {
  const _AddCapsule({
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartServiceProvider);
    final open = reel.isStoreOpen;
    final addable = reel.items.where((item) => item.canAddToCart).toList();
    final allInCart = addable.isNotEmpty &&
        addable.every(
          (item) => item.isPack
              ? cart.getPackQuantity('${item.id}', '${reel.restaurantId}') > 0
              : cart.isProductInCart('${item.id}', '${reel.restaurantId}'),
        );
    final multi = addable.length > 1;
    final total = multi
        ? addable.fold<double>(0, (sum, item) => sum + (item.price ?? 0))
        : reel.mealPrice;
    final priceLabel = multi
        ? 'reels.items_total'.tr(
            namedArgs: {
              'count': '${addable.length}',
              'total': '${total.round()}',
            },
          )
        : '${total.round()} DH';

    final closedLabel = reel.openingTime != null && reel.openingTime!.isNotEmpty
        ? 'reels.closed_opens_at'.tr(
            namedArgs: {'time': reel.openingTime!},
          )
        : 'common.closed_now'.tr();

    return ReelGlassSurface(
      borderRadius: BorderRadius.circular(28),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              open ? priceLabel : closedLabel,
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
          if (!open)
            _SolidChip(
              label: 'common.closed_now'.tr(),
              enabled: false,
              onTap: onAdd,
            )
          else if (allInCart && !multi)
            _InCartStepper(
              quantity: addable.first.isPack
                  ? cart.getPackQuantity(
                      '${addable.first.id}',
                      '${reel.restaurantId}',
                    )
                  : cart.getItemQuantity(
                      '${addable.first.id}',
                      '${reel.restaurantId}',
                    ),
              onMinus: () {
                final key = _cartKey(addable.first);
                unawaited(cart.decreaseQuantity(key));
              },
              onPlus: () {
                final key = _cartKey(addable.first);
                unawaited(cart.increaseQuantity(key));
              },
            )
          else if (allInCart)
            _SolidChip(
              label: 'reels.in_cart'.tr(),
              icon: Icons.check_rounded,
              onTap: () async {
                final picked = await showReelItemsSheet(
                  context: context,
                  reel: reel,
                  items: addable,
                );
                if (picked != null && picked.isNotEmpty) {
                  await onAddSelected?.call(picked);
                }
              },
            )
          else
            _SolidChip(
              label: multi ? 'reels.add_all'.tr() : 'reels.add_to_cart'.tr(),
              onTap: () async {
                if (multi) {
                  final picked = await showReelItemsSheet(
                    context: context,
                    reel: reel,
                    items: addable,
                  );
                  if (picked != null && picked.isNotEmpty) {
                    await onAddSelected?.call(picked);
                  }
                  return;
                }
                onAdd();
              },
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
    this.icon,
    this.enabled = true,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: enabled ? Colors.white : const Color(0xFF8A8A8A),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: enabled ? onTap : onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: Colors.black),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  color: enabled ? Colors.black : Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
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
