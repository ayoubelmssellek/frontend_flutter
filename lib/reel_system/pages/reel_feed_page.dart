import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../models/reel_feed_state.dart';
import '../models/reel_restaurant_group.dart';
import '../repositories/reel_repository.dart';
import '../widgets/reel_item.dart';
import 'package:food_app/theme/app_colors.dart';

class ReelFeedPage extends StatefulWidget {
  const ReelFeedPage({super.key});

  @override
  State<ReelFeedPage> createState() => _ReelFeedPageState();
}

class _ReelFeedPageState extends State<ReelFeedPage> {
  final ReelRepository _repo = ReelRepository();
  final PageController _verticalController = PageController();

  final List<ReelRestaurantGroup> _groups = [];
  final Map<int, int> _mealIndexByRestaurantPage = {};

  String? _nextCursor;
  bool _hasMore = true;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _activeRestaurantPage = 0;
  String _sourceLabel = 'Loading';
  String? _infoMessage;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    setState(() => _isLoading = true);
    try {
      final res = await _repo.fetchReels(perPage: 6);
      if (!mounted) return;
      setState(() {
        _groups
          ..clear()
          ..addAll(res.groups);
        _nextCursor = res.nextCursor;
        _hasMore = res.hasMore;
        _isLoading = false;
        _sourceLabel = res.sourceLabel;
        _infoMessage = res.infoMessage;
        _errorMessage = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = error.toString();
        _sourceLabel = 'Pexels';
        _infoMessage = 'Live source failed';
      });
    }
  }

  Future<void> _loadMoreIfNeeded(int index) async {
    if (_isLoadingMore || !_hasMore) return;
    if (index < _groups.length - 2) return;

    _isLoadingMore = true;
    try {
      final res = await _repo.fetchReels(cursor: _nextCursor, perPage: 6);
      if (!mounted) return;
      setState(() {
        _groups.addAll(res.groups);
        _nextCursor = res.nextCursor;
        _hasMore = res.hasMore;
        _isLoadingMore = false;
        _sourceLabel = res.sourceLabel;
        _infoMessage = res.infoMessage;
      });
    } catch (error) {
      _isLoadingMore = false;
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Pexels load failed: $error')));
    }
  }

  Future<void> _toggleLike(int restaurantPage, int mealIndex) async {
    final meal = _groups[restaurantPage].meals[mealIndex];
    final likeDelta = meal.isLiked ? -1 : 1;

    final updatedMeal = meal.copyWith(
      isLiked: !meal.isLiked,
      likes: meal.likes + likeDelta,
    );

    final updatedMeals = [..._groups[restaurantPage].meals];
    updatedMeals[mealIndex] = updatedMeal;

    setState(() {
      _groups[restaurantPage] = _groups[restaurantPage].copyWith(
        meals: updatedMeals,
      );
    });

    await _repo.toggleLike(updatedMeal.id);
  }

  @override
  void dispose() {
    _verticalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage != null) {
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.black,
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: Colors.redAccent,
                      size: 34,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Pexels reels failed',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _loadInitial,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: _isLoading
            ? const _ReelFeedSkeleton()
            : Stack(
                children: [
                  PageView.builder(
                    controller: _verticalController,
                    scrollDirection: Axis.vertical,
                    itemCount: _groups.length,
                    onPageChanged: (index) {
                      setState(() => _activeRestaurantPage = index);
                      _loadMoreIfNeeded(index);
                    },
                    itemBuilder: (context, restaurantPage) {
                      final group = _groups[restaurantPage];
                      final mealIndex =
                          _mealIndexByRestaurantPage[restaurantPage] ?? 0;

                      return Stack(
                        children: [
                          PageView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: group.meals.length,
                            reverse: true,
                            onPageChanged: (idx) {
                              setState(() {
                                _mealIndexByRestaurantPage[restaurantPage] =
                                    idx;
                              });
                            },
                            itemBuilder: (_, idx) {
                              final isActive =
                                  _activeRestaurantPage == restaurantPage &&
                                  ((_mealIndexByRestaurantPage[restaurantPage] ??
                                          0) ==
                                      idx);

                              return ReelItem(
                                reel: group.meals[idx],
                                isActive: isActive,
                                onLikeToggle: (_) =>
                                    _toggleLike(restaurantPage, idx),
                                onTrackView: (watchSeconds) {
                                  _repo.trackView(
                                    group.meals[idx].id,
                                    watchSeconds,
                                  );
                                },
                                onComment: () {},
                                onShare: () {},
                              );
                            },
                          ),
                          Positioned(
                            right: 0,
                            left: 0,
                            bottom: 178,
                            child: _HorizontalDotsIndicator(
                              count: group.meals.length,
                              currentIndex: mealIndex,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  Positioned(
                    top: 52,
                    left: 16,
                    child: _ReelsSourceBadge(
                      sourceLabel: _sourceLabel,
                      infoMessage: _infoMessage,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ReelsSourceBadge extends StatelessWidget {
  const _ReelsSourceBadge({
    required this.sourceLabel,
    required this.infoMessage,
  });

  final String sourceLabel;
  final String? infoMessage;

  @override
  Widget build(BuildContext context) {
    const isLive = true;
    return Container(
      constraints: const BoxConstraints(maxWidth: 220),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.58),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isLive ? const Color(0xFF22C55E) : AppColors.primary,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Source: Pexels Live',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
          if (infoMessage != null && infoMessage!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              infoMessage!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}

class _HorizontalDotsIndicator extends StatelessWidget {
  const _HorizontalDotsIndicator({
    required this.count,
    required this.currentIndex,
  });

  final int count;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    if (count <= 1) return const SizedBox.shrink();

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == currentIndex ? 16 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == currentIndex
                  ? AppColors.primary
                  : Colors.white30,
              borderRadius: BorderRadius.circular(20),
            ),
          ),
      ],
    );
  }
}

class _ReelFeedSkeleton extends StatelessWidget {
  const _ReelFeedSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: const Color(0xFF252525),
      highlightColor: const Color(0xFF343434),
      child: Container(
        color: Colors.black,
        child: Stack(
          children: [
            Positioned.fill(child: Container(color: const Color(0xFF111111))),
            Positioned(
              right: 12,
              top: MediaQuery.of(context).size.height * 0.34,
              child: Column(
                children: List.generate(
                  3,
                  (_) => Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 120,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(width: 78, height: 24, color: Colors.white),
                  const SizedBox(height: 10),
                  Container(width: 220, height: 30, color: Colors.white),
                  const SizedBox(height: 10),
                  Container(width: 260, height: 14, color: Colors.white),
                  const SizedBox(height: 8),
                  Container(width: 280, height: 12, color: Colors.white),
                  const SizedBox(height: 20),
                  Container(
                    width: double.infinity,
                    height: 46,
                    color: Colors.white,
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
