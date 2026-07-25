import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/meal_reel.dart';
import 'package:food_app/theme/app_colors.dart';

class ReelItem extends StatefulWidget {
  const ReelItem({
    super.key,
    required this.reel,
    required this.isActive,
    required this.onLikeToggle,
    required this.onTrackView,
    required this.onComment,
    required this.onShare,
  });

  final MealReel reel;
  final bool isActive;
  final ValueChanged<MealReel> onLikeToggle;
  final ValueChanged<int> onTrackView;
  final VoidCallback onComment;
  final VoidCallback onShare;

  @override
  State<ReelItem> createState() => _ReelItemState();
}

class _ReelItemState extends State<ReelItem> {
  VideoPlayerController? _controller;
  Timer? _watchTimer;
  int _watchSeconds = 0;
  bool _tracked = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  @override
  void didUpdateWidget(covariant ReelItem oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.reel.id != widget.reel.id) {
      _disposeVideo();
      _watchSeconds = 0;
      _tracked = false;
      _initVideo();
      return;
    }

    if (oldWidget.isActive != widget.isActive) {
      _updatePlayState();
    }
  }

  Future<void> _initVideo() async {
    _controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.reel.hlsUrl ?? widget.reel.videoUrl),
    );

    // Start playing immediately without waiting for full buffer (TikTok style)
    _controller!.initialize().then((_) {
      if (!mounted) return;
      _controller!.setLooping(true);
      _controller!.play(); // Auto-play as soon as data arrives
      _startWatchTicker();
      setState(() {});
    });

    if (mounted) {
      setState(() {});
    }
  }

  void _updatePlayState() {
    if (_controller == null || !_controller!.value.isInitialized) return;

    if (widget.isActive) {
      _controller!.play();
      _startWatchTicker();
    } else {
      _controller!.pause();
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

  void _disposeVideo() {
    _stopWatchTicker();
    _controller?.dispose();
    _controller = null;
  }

  @override
  void dispose() {
    _disposeVideo();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const accent = AppColors.primary;

    return GestureDetector(
      onTap: () {
        if (_controller == null || !_controller!.value.isInitialized) return;
        if (_controller!.value.isPlaying) {
          _controller!.pause();
          _stopWatchTicker();
        } else {
          _controller!.play();
          _startWatchTicker();
        }
        setState(() {});
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          _buildVideoBackground(),
          _TopOverlayBar(),
          Positioned(
            right: 12,
            top: MediaQuery.of(context).size.height * 0.34,
            child: _ActionRail(
              reel: widget.reel,
              onLike: () => widget.onLikeToggle(widget.reel),
              onComment: widget.onComment,
              onShare: widget.onShare,
            ),
          ),
          _BottomOverlay(reel: widget.reel),
          _BottomActionBar(reel: widget.reel),
          if (_controller != null &&
              _controller!.value.isInitialized &&
              !_controller!.value.isPlaying)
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
    if (controller == null || !controller.value.isInitialized) {
      return Container(color: Colors.black);
    }

    // Show video immediately while downloading (true TikTok style)
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: controller.value.size.width,
        height: controller.value.size.height,
        child: VideoPlayer(controller),
      ),
    );
  }
}

class _TopOverlayBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 48, 14, 22),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x99000000), Color(0x33000000), Color(0x00000000)],
          ),
        ),
        child: Row(
          children: [
            _GlassIconButton(icon: Icons.tune_rounded, onTap: () {}),
            const SizedBox(width: 8),
            _GlassIconButton(icon: Icons.search_rounded, onTap: () {}),
          ],
        ),
      ),
    );
  }
}

class _ActionRail extends StatelessWidget {
  const _ActionRail({
    required this.reel,
    required this.onLike,
    required this.onComment,
    required this.onShare,
  });

  final MealReel reel;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onShare;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _ReelActionButton(
          icon: reel.isLiked ? Icons.favorite_rounded : Icons.favorite_border,
          countLabel: _formatCount(reel.likes),
          active: reel.isLiked,
          onTap: onLike,
        ),
        const SizedBox(height: 14),
        _ReelActionButton(
          icon: Icons.chat_bubble_outline_rounded,
          countLabel: _formatCount(reel.comments),
          active: false,
          onTap: onComment,
        ),
        const SizedBox(height: 14),
        _ReelActionButton(
          icon: Icons.reply_rounded,
          countLabel: _formatCount(reel.shares),
          active: false,
          onTap: onShare,
        ),
      ],
    );
  }

  String _formatCount(int value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}m';
    }
    if (value >= 1000) {
      return '${(value / 1000).toStringAsFixed(1)}k';
    }
    return value.toString();
  }
}

class _BottomOverlay extends StatelessWidget {
  const _BottomOverlay({required this.reel});

  final MealReel reel;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 84,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 46, 16, 24),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xAA000000), Color(0xCC000000)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _PillTag(text: reel.mealCategory),
            const SizedBox(height: 10),
            Text(
              reel.mealName,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                shadows: [Shadow(color: Colors.black54, blurRadius: 8)],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  color: Colors.white70,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  '${reel.restaurantName}  •  ${reel.distanceLabel}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              reel.mealDescription,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.3,
                shadows: [Shadow(color: Colors.black45, blurRadius: 6)],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(
                  Icons.star_rounded,
                  color: Color(0xFFFFC107),
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  '${reel.mealRating} (${reel.reviewCount})',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomActionBar extends StatelessWidget {
  const _BottomActionBar({required this.reel});

  final MealReel reel;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x44000000), Color(0xFF1a1a1a)],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.4),
              blurRadius: 20,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              // Menu Button
              Expanded(
                child: OutlinedButton(
                  onPressed: () {},
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: const BorderSide(color: Colors.white54, width: 1.5),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Menu',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Add to Cart Button
              Expanded(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF824D), AppColors.primary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withOpacity(0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: () {},
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Add to Cart',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Price Display
              Text(
                '\$${reel.mealPrice.toStringAsFixed(2)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReelActionButton extends StatefulWidget {
  const _ReelActionButton({
    required this.icon,
    required this.countLabel,
    required this.onTap,
    required this.active,
  });

  final IconData icon;
  final String countLabel;
  final VoidCallback onTap;
  final bool active;

  @override
  State<_ReelActionButton> createState() => _ReelActionButtonState();
}

class _ReelActionButtonState extends State<_ReelActionButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      lowerBound: 1.0,
      upperBound: 1.35,
    )..value = 1.0;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleTap() async {
    await _controller.forward();
    await _controller.reverse();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final bg = widget.active
        ? const [Color(0xFFFF4D6D), Color(0xFFFF1E56)]
        : const [Color(0x55FFFFFF), Color(0x22FFFFFF)];

    return Column(
      children: [
        Text(
          widget.countLabel,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            shadows: [Shadow(color: Colors.black87, blurRadius: 8)],
          ),
        ),
        const SizedBox(height: 6),
        FadeTransition(
          opacity: _controller.drive(Tween(begin: 0.88, end: 1.0)),
          child: ScaleTransition(
            scale: _controller,
            child: InkWell(
              onTap: _handleTap,
              borderRadius: BorderRadius.circular(25),
              child: Ink(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: bg),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white24),
                  boxShadow: widget.active
                      ? [
                          BoxShadow(
                            color: const Color(0xFFFF1E56).withOpacity(0.5),
                            blurRadius: 16,
                          ),
                        ]
                      : null,
                ),
                child: Icon(widget.icon, color: Colors.white, size: 24),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PillTag extends StatelessWidget {
  const _PillTag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _GlassIconButton extends StatelessWidget {
  const _GlassIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white30),
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      ),
    );
  }
}
