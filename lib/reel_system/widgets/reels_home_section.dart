import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../models/meal_reel.dart';
import '../pages/reel_feed_page.dart';
import '../repositories/reel_repository.dart';
import '../services/reel_session.dart';
import 'package:food_app/theme/app_colors.dart';

class ReelsHomeSection extends StatefulWidget {
  const ReelsHomeSection({super.key});

  @override
  State<ReelsHomeSection> createState() => _ReelsHomeSectionState();
}

class _ReelsHomeSectionState extends State<ReelsHomeSection> {
  final ReelRepository _repo = ReelRepository();
  List<MealReel> _preview = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    try {
      final res = await _repo.fetchReels(perPage: 6);
      final meals = <MealReel>[];
      for (final group in res.groups) {
        meals.addAll(group.meals);
        if (meals.length >= 3) break;
      }
      if (!mounted) return;
      ReelSession.instance.remember(res);
      final warm = <MealReel>[];
      for (final group in res.groups) {
        warm.addAll(group.meals);
        if (warm.length >= 2) break;
      }
      ReelSession.instance.warm(warm);
      if (mounted) {
        for (final meal in meals.take(3)) {
          final thumb = meal.thumbnailUrl.trim();
          if (thumb.isEmpty) continue;
          precacheImage(NetworkImage(thumb), context);
        }
      }
      setState(() {
        _preview = meals.take(3).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _preview = const [];
        _loading = false;
      });
    }
  }

  void _openFeed({int? reelId}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ReelFeedPage(initialReelId: reelId),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // No empty red placeholder — hide the whole block until reels exist.
    if (!_loading && _preview.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'reels.title'.tr(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => _openFeed(),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'reels.see_all'.tr(),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right_rounded, size: 18),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 168,
            child: _loading
                ? const _PreviewSkeleton()
                : Row(
                    children: [
                      for (var i = 0; i < _preview.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: _ReelPreviewCard(
                            reel: _preview[i],
                            onTap: () => _openFeed(reelId: _preview[i].id),
                          ),
                        ),
                      ],
                      // Keep layout stable if fewer than 3 loaded.
                      for (var i = _preview.length; i < 3; i++) ...[
                        const SizedBox(width: 10),
                        const Expanded(child: SizedBox()),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ReelPreviewCard extends StatelessWidget {
  const _ReelPreviewCard({required this.reel, required this.onTap});

  final MealReel reel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (reel.thumbnailUrl.isNotEmpty)
              Image.network(
                reel.thumbnailUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: const Color(0xFF222222),
                ),
              )
            else
              Container(color: const Color(0xFF222222)),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withOpacity(0.05),
                    Colors.black.withOpacity(0.75),
                  ],
                ),
              ),
            ),
            const Positioned(
              top: 8,
              right: 8,
              child: Icon(
                Icons.play_circle_fill_rounded,
                color: Colors.white,
                size: 26,
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    reel.mealName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      height: 1.2,
                    ),
                  ),
                  if (reel.createdAt != null)
                    Text(
                      _reelDate(reel.createdAt!),
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _reelDate(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  return '$day/$month/${local.year}';
}

class _PreviewSkeleton extends StatelessWidget {
  const _PreviewSkeleton();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFE8E8E8),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
