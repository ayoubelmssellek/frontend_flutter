import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:video_player/video_player.dart';

import 'package:food_app/pages/cart/cart_checkout_nav.dart';
import 'package:food_app/pages/cart/services/cart_service.dart';
import 'package:food_app/pages/home/search_page.dart';
import 'package:food_app/providers/cart/cart_provider.dart';

import '../models/meal_reel.dart';
import '../services/reel_session.dart';
import '../services/reel_video_pool.dart';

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

  void _updatePlayState() {
    if (!_inTree || !_controllerUsable) return;
    final controller = _controller!;
    if (!controller.value.isInitialized) return;

    if (widget.isActive && ReelSession.instance.audible.value) {
      controller.setVolume(_muted ? 0 : 1);
      controller.play();
      _startWatchTicker();
    } else {
      controller.pause();
      controller.seekTo(Duration.zero);
      _stopWatchTicker();
    }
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

  @override
  void dispose() {
    _inTree = false;
    ReelSession.instance.audible.removeListener(_onAudibleChanged);
    _stopWatchTicker();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        final controller = _controller;
        if (controller == null || !controller.value.isInitialized) return;
        if (controller.value.isPlaying) {
          controller.pause();
          _stopWatchTicker();
        } else {
          controller.play();
          _startWatchTicker();
        }
        setState(() {});
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildVideoBackground(),
          _TopOverlayBar(onBack: widget.onBack),
          _DishSheet(
            reel: widget.reel,
            muted: _muted,
            onOpenMenu: widget.onOpenMenu,
            onAddToCart: widget.onAddToCart,
            onSave: () => widget.onLikeToggle(widget.reel),
            onShare: widget.onShare,
            onToggleMute: () {
              final controller = _controller;
              if (controller == null) return;
              setState(() {
                _muted = !_muted;
                controller.setVolume(_muted ? 0 : 1);
              });
            },
          ),
          if (_controller != null &&
              _controller!.value.isInitialized &&
              !_controller!.value.isPlaying &&
              widget.isActive)
            const Center(
              child: Icon(
                Icons.play_circle_fill_rounded,
                size: 72,
                color: Colors.white70,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVideoBackground() {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.reel.thumbnailUrl.isNotEmpty)
          Image.network(
            widget.reel.thumbnailUrl,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const ColoredBox(color: Colors.black),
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
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: [0.58, 0.78, 1],
              colors: [Color(0x00000000), Color(0x66000000), Color(0xE6000000)],
            ),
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

class _TopOverlayBar extends StatelessWidget {
  const _TopOverlayBar({required this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
          child: Row(
            textDirection: ui.TextDirection.ltr,
            children: [
              if (onBack != null)
                _PlainIconButton(
                  icon: Icons.arrow_back_ios_new_rounded,
                  onTap: onBack!,
                ),
              const Spacer(),
              const _ReelCartButton(),
              _PlainIconButton(
                icon: Icons.search_rounded,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const SearchPage()),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DishSheet extends StatelessWidget {
  const _DishSheet({
    required this.reel,
    required this.muted,
    required this.onOpenMenu,
    required this.onAddToCart,
    required this.onSave,
    required this.onShare,
    required this.onToggleMute,
  });

  final MealReel reel;
  final bool muted;
  final VoidCallback onOpenMenu;
  final VoidCallback onAddToCart;
  final VoidCallback onSave;
  final VoidCallback onShare;
  final VoidCallback onToggleMute;

  @override
  Widget build(BuildContext context) {
    final addable = reel.items.where((item) => item.canAddToCart).toList();
    final shownPrice = addable.length > 1
        ? addable.fold<double>(0, (sum, item) => sum + (item.price ?? 0))
        : reel.mealPrice;
    final price = NumberFormat.currency(
      name: 'MAD',
      symbol: '',
      decimalDigits: shownPrice == shownPrice.roundToDouble() ? 0 : 2,
    ).format(shownPrice).trim();
    final rating = reel.mealRating > 0 ? reel.mealRating.toStringAsFixed(1) : null;
    final reviews = reel.reviewCount > 0 ? ' (${reel.reviewCount})' : '';
    final distance = reel.distanceLabel.trim();

    return Positioned(
      left: 14,
      right: 14,
      bottom: 0,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                textDirection: ui.TextDirection.ltr,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          reel.mealName.isNotEmpty
                              ? reel.mealName
                              : reel.restaurantName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            height: 1.05,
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
                              fontSize: 13.5,
                              height: 1.2,
                              shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                            ),
                          ),
                        ],
                        if (reel.items.length > 1) ...[
                          const SizedBox(height: 6),
                          _ReelLinkedList(items: reel.items),
                        ],
                        if (reel.createdAt != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            DateFormat.yMMMd(context.locale.languageCode)
                                .format(reel.createdAt!.toLocal()),
                            style: const TextStyle(
                              color: Color(0xE6FFFFFF),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Icon(
                              Icons.storefront_outlined,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                distance.isEmpty
                                    ? reel.restaurantName
                                    : '${reel.restaurantName}  ·  $distance',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (rating != null) ...[
                          const SizedBox(height: 8),
                          _RatingPill(
                            color: const Color(0xFF3DDC84),
                            text: reviews.isEmpty ? rating : '$rating$reviews',
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _SideAction(
                        icon: reel.isLiked
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        iconColor: reel.isLiked
                            ? const Color(0xFFFF2D55)
                            : Colors.white,
                        label: 'reels.like'.tr(),
                        onTap: onSave,
                      ),
                      const SizedBox(height: 16),
                      _SideAction(
                        icon: Icons.ios_share_rounded,
                        label: 'reels.share'.tr(),
                        onTap: onShare,
                      ),
                      const SizedBox(height: 16),
                      _SideAction(
                        icon: muted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        label: '',
                        onTap: onToggleMute,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                height: 50,
                padding: const EdgeInsets.only(left: 14, right: 12),
                decoration: BoxDecoration(
                  color: const Color(0xF2151515),
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Row(
                  textDirection: ui.TextDirection.ltr,
                  children: [
                    GestureDetector(
                      onTap: onOpenMenu,
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          const Icon(Icons.restaurant_outlined, color: Colors.white, size: 18),
                          const SizedBox(width: 6),
                          Text(
                            'reels.menu'.tr(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    _ReelAddButton(reel: reel, onAddToCart: onAddToCart),
                    const SizedBox(width: 10),
                    Text(
                      '$price DH',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RatingPill extends StatelessWidget {
  const _RatingPill({required this.color, required this.text});

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0x66000000),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, color: color, size: 14),
          const SizedBox(width: 3),
          Text(
            text,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _SideAction extends StatelessWidget {
  const _SideAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor = Colors.white,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 48,
        child: Column(
          children: [
            Icon(
              icon,
              color: iconColor,
              size: 24,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
            ),
            if (label.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReelAddButton extends ConsumerWidget {
  const _ReelAddButton({required this.reel, required this.onAddToCart});

  final MealReel reel;
  final VoidCallback onAddToCart;

  bool _inCart(CartService cart, ReelLinkedItem item) {
    final shopId = reel.restaurantId.toString();
    if (item.isPack) {
      return cart.getPackQuantity('${item.id}', shopId) > 0;
    }
    return cart.isProductInCart('${item.id}', shopId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartServiceProvider);
    final open = reel.isStoreOpen;
    final addable = reel.items.where((item) => item.canAddToCart).toList();
    final allInCart =
        addable.isNotEmpty && addable.every((item) => _inCart(cart, item));
    final label = !open
        ? 'common.closed_now'.tr()
        : allInCart
            ? 'reels.in_cart'.tr()
            : addable.length > 1
                ? 'reels.add_all'.tr()
                : 'reels.add_to_cart'.tr();

    return GestureDetector(
      onTap: onAddToCart,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: open ? const Color(0xFFFF7A1A) : const Color(0xFF8A8A8A),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            const Icon(Icons.shopping_cart_outlined, color: Colors.white, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReelCartButton extends ConsumerWidget {
  const _ReelCartButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartServiceProvider).totalItems;
    return GestureDetector(
      onTap: () => openCartCheckoutOrWeighableRequest(context, ref),
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Icon(
              Icons.shopping_cart_outlined,
              color: Colors.white,
              size: 26,
              shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
            ),
            if (count > 0)
              Positioned(
                right: -6,
                top: -6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF7A1A),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    count > 9 ? '9+' : '$count',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlainIconButton extends StatelessWidget {
  const _PlainIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(
          icon,
          color: Colors.white,
          size: 26,
          shadows: const [Shadow(color: Colors.black54, blurRadius: 6)],
        ),
      ),
    );
  }
}

class _ReelLinkedList extends StatefulWidget {
  const _ReelLinkedList({required this.items});

  final List<ReelLinkedItem> items;

  @override
  State<_ReelLinkedList> createState() => _ReelLinkedListState();
}

class _ReelLinkedListState extends State<_ReelLinkedList> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final extra = widget.items.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => setState(() => _open = !_open),
          behavior: HitTestBehavior.opaque,
          child: Text(
            _open
                ? 'reels.hide_items'.tr()
                : 'reels.show_items'.tr(namedArgs: {'count': '$extra'}),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13,
              decoration: TextDecoration.underline,
              decorationColor: Colors.white,
              shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
            ),
          ),
        ),
        if (_open)
          for (final item in widget.items)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                _line(item),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                ),
              ),
            ),
      ],
    );
  }

  String _line(ReelLinkedItem item) {
    final label = item.isPack ? '${'reels.pack'.tr()}: ${item.name}' : item.name;
    if (item.isVariablePrice) {
      return '$label · ${'reels.price_in_store'.tr()}';
    }
    final amount = item.price?.round() ?? 0;
    return '$label · $amount DH';
  }
}
