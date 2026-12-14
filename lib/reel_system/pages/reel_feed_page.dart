import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shimmer/shimmer.dart';

import 'package:food_app/config/feature_flags_defaults.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/services/active_route.dart';
import 'package:food_app/services/feature_flags_service.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

import '../models/meal_reel.dart';
import '../models/reel_restaurant_group.dart';
import '../repositories/reel_repository.dart';
import '../services/reel_session.dart';
import '../services/reel_video_pool.dart';
import '../widgets/reel_item.dart';

class ReelFeedPage extends ConsumerStatefulWidget {
  const ReelFeedPage({super.key, this.initialReelId});

  final int? initialReelId;

  @override
  ConsumerState<ReelFeedPage> createState() => _ReelFeedPageState();
}

class _ReelFeedPageState extends ConsumerState<ReelFeedPage> with RouteAware {
  final ReelRepository _repo = ReelRepository();
  ReelVideoPool get _videoPool => ReelSession.instance.pool;
  final PageController _verticalController = PageController();

  final List<ReelRestaurantGroup> _groups = [];
  final Map<int, int> _mealIndexByRestaurantPage = {};

  String? _nextCursor;
  bool _hasMore = true;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  int _activeRestaurantPage = 0;
  String? _errorMessage;
  bool _routeSubscribed = false;

  late final String _routeId;

  @override
  void initState() {
    super.initState();
    _routeId = ActiveRoute.reel(widget.initialReelId);
    ActiveRoute.enter(_routeId);
    FeatureFlagsService.instance.addListener(_onFlagsChanged);
    if (!FeatureFlagsService.instance.isOn(FeatureFlagKeys.clientReels)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.maybePop(context);
      });
      return;
    }
    final cached = ReelSession.instance.feed;
    if (cached != null && cached.groups.isNotEmpty) {
      _groups.addAll(cached.groups);
      _nextCursor = cached.nextCursor;
      _hasMore = cached.hasMore;
      _isLoading = false;
    }
    ReelSession.instance.audible.value = true;
    _loadInitial(silent: _groups.isNotEmpty);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (!_routeSubscribed && route is PageRoute<dynamic>) {
      reelRouteObserver.subscribe(this, route);
      _routeSubscribed = true;
    }
  }

  @override
  void didPushNext() {
    ReelSession.instance.stopPlayback();
  }

  @override
  void didPopNext() {
    ReelSession.instance.audible.value = true;
  }

  @override
  void didPop() {
    ReelSession.instance.stopPlayback();
  }

  void _onFlagsChanged() {
    if (!FeatureFlagsService.instance.isOn(FeatureFlagKeys.clientReels) &&
        mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) return;
        Navigator.maybePop(context);
      });
    }
  }

  @override
  void dispose() {
    ActiveRoute.leave(_routeId);
    reelRouteObserver.unsubscribe(this);
    ReelSession.instance.stopPlayback();
    FeatureFlagsService.instance.removeListener(_onFlagsChanged);
    _verticalController.dispose();
    _videoPool.dispose();
    super.dispose();
  }

  Future<void> _loadInitial({bool silent = false}) async {
    if (!silent) setState(() => _isLoading = true);
    try {
      final res = await _repo.fetchReels(perPage: 8);
      if (!mounted) return;
      ReelSession.instance.remember(res);
      setState(() {
        _groups
          ..clear()
          ..addAll(res.groups);
        _nextCursor = res.nextCursor;
        _hasMore = res.hasMore;
        _isLoading = false;
        _errorMessage = null;
      });

      if (widget.initialReelId != null) {
        _jumpToReel(widget.initialReelId!);
      }
      await _prefetchAround(_activeRestaurantPage);
    } catch (error) {
      if (!mounted) return;
      if (silent && _groups.isNotEmpty) return;
      setState(() {
        _isLoading = false;
        _errorMessage = error.toString();
      });
    }
  }

  void _jumpToReel(int reelId) {
    for (var g = 0; g < _groups.length; g++) {
      final mealIndex =
          _groups[g].meals.indexWhere((meal) => meal.id == reelId);
      if (mealIndex >= 0) {
        _activeRestaurantPage = g;
        _mealIndexByRestaurantPage[g] = mealIndex;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_verticalController.hasClients) {
            _verticalController.jumpToPage(g);
          }
        });
        break;
      }
    }
  }

  List<MealReel> _adjacentClips(int restaurantPage) {
    if (_groups.isEmpty ||
        restaurantPage < 0 ||
        restaurantPage >= _groups.length) {
      return const [];
    }

    final currentMealIndex = _mealIndexByRestaurantPage[restaurantPage] ?? 0;
    final meals = _groups[restaurantPage].meals;
    if (meals.isEmpty) return const [];

    final current = meals[currentMealIndex.clamp(0, meals.length - 1)];
    final clips = <MealReel>[current];

    if (currentMealIndex + 1 < meals.length) {
      clips.add(meals[currentMealIndex + 1]);
    } else if (restaurantPage + 1 < _groups.length &&
        _groups[restaurantPage + 1].meals.isNotEmpty) {
      clips.add(_groups[restaurantPage + 1].meals.first);
    }
    if (currentMealIndex > 0) {
      clips.add(meals[currentMealIndex - 1]);
    } else if (restaurantPage > 0 &&
        _groups[restaurantPage - 1].meals.isNotEmpty) {
      clips.add(_groups[restaurantPage - 1].meals.last);
    }

    return clips;
  }

  Future<void> _prefetchAround(int restaurantPage) async {
    final clips = _adjacentClips(restaurantPage);
    if (clips.isEmpty) return;
    _videoPool.retainOnly(clips);
    await _videoPool.warmInOrder(clips);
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
      });
      await _prefetchAround(index);
    } catch (error) {
      _isLoadingMore = false;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('reels.load_more_failed'.tr())),
      );
    }
  }

  Future<void> _toggleLike(int restaurantPage, int mealIndex) async {
    final meal = _groups[restaurantPage].meals[mealIndex];
    final previousLiked = meal.isLiked;
    final previousLikes = meal.likes;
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

    try {
      final liked = await _repo.toggleLike(updatedMeal.id);
      if (!mounted) return;
      final synced = updatedMeal.copyWith(
        isLiked: liked,
        likes: liked
            ? (previousLiked ? previousLikes : previousLikes + 1)
            : (previousLiked ? previousLikes - 1 : previousLikes),
      );
      final syncedMeals = [..._groups[restaurantPage].meals];
      syncedMeals[mealIndex] = synced;
      setState(() {
        _groups[restaurantPage] = _groups[restaurantPage].copyWith(
          meals: syncedMeals,
        );
      });
    } on DioException catch (e) {
      if (!mounted) return;
      final reverted = meal.copyWith(
        isLiked: previousLiked,
        likes: previousLikes,
      );
      final revertedMeals = [..._groups[restaurantPage].meals];
      revertedMeals[mealIndex] = reverted;
      setState(() {
        _groups[restaurantPage] = _groups[restaurantPage].copyWith(
          meals: revertedMeals,
        );
      });
      final status = e.response?.statusCode;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            status == 401
                ? 'reels.sign_in_to_like'.tr()
                : 'reels.like_failed'.tr(),
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      final reverted = meal.copyWith(
        isLiked: previousLiked,
        likes: previousLikes,
      );
      final revertedMeals = [..._groups[restaurantPage].meals];
      revertedMeals[mealIndex] = reverted;
      setState(() {
        _groups[restaurantPage] = _groups[restaurantPage].copyWith(
          meals: revertedMeals,
        );
      });
    }
  }

  String _reelDeepLink(MealReel reel) =>
      'https://uniqque.app/open/reel/${reel.id}';

  Future<void> _shareReel(MealReel reel) async {
    final link = _reelDeepLink(reel);

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'reels.share_title'.tr(namedArgs: {'name': reel.mealName}),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'reels.share_opens_app'.tr(),
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.65)),
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: Color(0x33FFFFFF),
                    child: Icon(Icons.link_rounded, color: Colors.white),
                  ),
                  title: Text(
                    'reels.copy_link'.tr(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    link,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                  ),
                  onTap: () async {
                    await Clipboard.setData(ClipboardData(text: link));
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('reels.link_copied'.tr())),
                    );
                    _bumpShareCount(reel);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: Color(0x33FFFFFF),
                    child: Icon(Icons.ios_share_rounded, color: Colors.white),
                  ),
                  title: Text(
                    'reels.share_to'.tr(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'reels.share_to_hint'.tr(),
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                  ),
                  onTap: () async {
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                    final text = [
                      reel.mealName,
                      if (reel.restaurantName.isNotEmpty)
                        reel.restaurantName,
                      link,
                    ].join('\n');
                    await Share.share(text, subject: reel.mealName);
                    if (!mounted) return;
                    _bumpShareCount(reel);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _bumpShareCount(MealReel reel) {
    final restaurantPage = _activeRestaurantPage;
    final mealIndex = _mealIndexByRestaurantPage[restaurantPage] ?? 0;
    if (restaurantPage >= _groups.length) return;
    if (mealIndex >= _groups[restaurantPage].meals.length) return;

    final meal = _groups[restaurantPage].meals[mealIndex];
    if (meal.id != reel.id) return;

    final updated = meal.copyWith(shares: meal.shares + 1);
    final meals = [..._groups[restaurantPage].meals];
    meals[mealIndex] = updated;
    setState(() {
      _groups[restaurantPage] =
          _groups[restaurantPage].copyWith(meals: meals);
    });
  }

  void _showCommentsSheet(MealReel reel) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1A1A1A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'reels.comments_title'.tr(namedArgs: {'name': reel.mealName}),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  reel.comments > 0
                      ? 'reels.comments_count'.tr(
                          namedArgs: {'count': reel.comments.toString()},
                        )
                      : 'reels.comments_empty'.tr(),
                  style: const TextStyle(color: Colors.white70, height: 1.4),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text('reels.close'.tr()),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openMenu(MealReel reel) async {
    if (reel.restaurantId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('reels.store_not_linked'.tr())),
      );
      return;
    }

    await openStoreProfileById(
      context: context,
      ref: ref,
      storeId: reel.restaurantId,
      initialProductId:
          reel.mealId > 0 ? reel.mealId.toString() : null,
    );
  }

  /// Cart photos use the same storage path as the store menu.
  /// A full `.../storage/products/x.jpg` URL is cut back to `products/x.jpg`.
  String _productImagePath(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return '';
    const marker = '/storage/';
    final index = value.indexOf(marker);
    if (index >= 0) return value.substring(index + marker.length);
    return value;
  }

  Future<void> _addToCart(MealReel reel) async {
    if (reel.restaurantId <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('reels.store_not_linked'.tr())),
      );
      return;
    }

    if (!reel.isStoreOpen) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('api.store_closed_cannot_order'.tr())),
      );
      return;
    }

    final linked = reel.items.where((item) => item.canAddToCart).toList();
    if (linked.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reel.items.any((item) => item.isVariablePrice)
                ? 'reels.price_in_store'.tr()
                : 'reels.product_not_linked'.tr(),
          ),
        ),
      );
      return;
    }

    try {
      final cart = ref.read(cartServiceProvider);
      await cart.ensureInitialized();
      final shopId = reel.restaurantId.toString();
      final fresh = <ReelLinkedItem>[];
      final already = <ReelLinkedItem>[];
      for (final item in linked) {
        final inCart = item.isPack
            ? cart.getPackQuantity('${item.id}', shopId) > 0
            : cart.isProductInCart('${item.id}', shopId);
        if (inCart) {
          already.add(item);
        } else {
          fresh.add(item);
        }
      }
      for (final item in fresh) {
        final image = _productImagePath(item.image);
        final store = <String, dynamic>{
          'business_owner_id': reel.restaurantId,
          'restaurantName': reel.restaurantName,
          'shop_avatar': reel.restaurantLogo,
          'shop_cover': reel.shopCover,
          'shop_location': reel.shopLocation,
          'shop_phone': reel.shopPhone,
          'business_type': reel.businessType,
          'opening_time': reel.openingTime,
          'closing_time': reel.closingTime,
          'is_available': reel.isAvailable,
          'is_active': reel.isActive,
          'shop_rating': reel.mealRating,
          'analytics_source': 'reel',
        };
        if (item.isPack) {
          await cart.addPackItem({
            'id': item.id,
            'pack_id': item.id,
            'pack_name': item.name,
            'name': item.name,
            'pack_price': item.price,
            'price': item.price,
            'final_price': item.finalPrice ?? item.price,
            'image': image,
            'pack_image': image,
            ...store,
          });
        } else {
          await cart.addItem({
            'id': item.id,
            'product_name': item.name,
            'name': item.name,
            'price': item.price,
            'final_price': item.finalPrice ?? item.price,
            'base_price': item.basePrice ?? item.price,
            'has_offer': item.hasOffer,
            'discount_amount': item.discountAmount,
            'image': image,
            'product_image': image,
            'is_variable_price': item.isVariablePrice,
            'unit': item.unit,
            ...store,
          });
        }
      }
      if (!mounted || already.isEmpty) return;
      final message = already.length == 1
          ? 'reels.already_in_cart'.tr(namedArgs: {'name': already.first.name})
          : 'reels.already_many'.tr(namedArgs: {'count': '${already.length}'});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('reels.add_to_cart_failed'.tr())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_errorMessage != null) {
      return Scaffold(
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
                  Text(
                    'reels.load_failed'.tr(),
                    style: const TextStyle(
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
                    child: Text('reels.retry'.tr()),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
        backgroundColor: Colors.black,
        body: _isLoading
            ? const _ReelFeedSkeleton()
            : Stack(
                children: [
                  PageView.builder(
                    controller: _verticalController,
                    scrollDirection: Axis.vertical,
                  allowImplicitScrolling: true,
                    itemCount: _groups.length,
                    onPageChanged: (index) {
                      setState(() => _activeRestaurantPage = index);
                      _loadMoreIfNeeded(index);
                    _prefetchAround(index);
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
                          allowImplicitScrolling: true,
                            onPageChanged: (idx) {
                              setState(() {
                                _mealIndexByRestaurantPage[restaurantPage] =
                                    idx;
                              });
                            _prefetchAround(restaurantPage);
                            },
                            itemBuilder: (_, idx) {
                              final isActive =
                                  _activeRestaurantPage == restaurantPage &&
                                ((_mealIndexByRestaurantPage[
                                            restaurantPage] ??
                                          0) ==
                                      idx);

                              return ReelItem(
                                reel: group.meals[idx],
                                isActive: isActive,
                              videoPool: _videoPool,
                                onLikeToggle: (_) =>
                                    _toggleLike(restaurantPage, idx),
                                onTrackView: (watchSeconds) {
                                  _repo.trackView(
                                    group.meals[idx].id,
                                    watchSeconds,
                                  );
                                },
                              onComment: () =>
                                  _showCommentsSheet(group.meals[idx]),
                              onShare: () => _shareReel(group.meals[idx]),
                              onOpenMenu: () =>
                                  _openMenu(group.meals[idx]),
                              onAddToCart: () =>
                                  _addToCart(group.meals[idx]),
                              onBack: () => Navigator.of(context).maybePop(),
                              );
                            },
                          ),
                          Positioned(
                            right: 0,
                            left: 0,
                          top: 92,
                            child: _HorizontalDotsIndicator(
                              count: group.meals.length,
                              currentIndex: mealIndex,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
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
              color: i == currentIndex ? AppColors.primary : Colors.white30,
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
