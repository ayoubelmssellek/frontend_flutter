// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:shimmer/shimmer.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/pages/restaurant_profile/uniqque_market_page.dart';
import 'package:food_app/utils/market_style.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/services/analytics_service.dart';
import 'package:food_app/utils/whole_dirham.dart';

const Color _bg = greyBg;
const Color _text = AppColors.ink;
const Color _muted = AppColors.muted;
const Color _brand = AppColors.primary;
const Color _brandDark = AppColors.primaryActive;
const Color _card = Colors.white;

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  static const String _recentKey = 'search_recent_queries_v1';
  static const Duration _trendingCacheTtl = Duration(minutes: 10);
  static final RegExp _arabicChars = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]',
  );

  static DateTime? _cachedTrendingAt;
  static List<String>? _cachedTrendingSearches;
  static List<Map<String, dynamic>>? _cachedTrendingProducts;
  static List<Map<String, dynamic>>? _cachedTrendingRestaurants;

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  Timer? _debounce;
  int _requestId = 0;

  bool _loadingTrending = true;
  bool _loadingResults = false;
  bool _isArabicInput = false;
  String? _error;

  List<String> _recentSearches = <String>[];
  List<String> _trendingSearches = <String>[];

  List<Map<String, dynamic>> _trendingProducts = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _trendingRestaurants = <Map<String, dynamic>>[];

  List<Map<String, dynamic>> _products = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _restaurants = <Map<String, dynamic>>[];

  String get _query => _controller.text.trim();

  bool get _hasAnyResults => _products.isNotEmpty || _restaurants.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _loadRecentSearches();

    final hasFreshCache =
        _cachedTrendingAt != null &&
        DateTime.now().difference(_cachedTrendingAt!) <= _trendingCacheTtl &&
        _cachedTrendingSearches != null &&
        _cachedTrendingProducts != null &&
        _cachedTrendingRestaurants != null;

    if (hasFreshCache) {
      if (!mounted) return;
      setState(() {
        _trendingSearches = List<String>.from(_cachedTrendingSearches!);
        _trendingProducts = List<Map<String, dynamic>>.from(
          _cachedTrendingProducts!,
        );
        _trendingRestaurants = List<Map<String, dynamic>>.from(
          _cachedTrendingRestaurants!,
        );
        _loadingTrending = false;
      });

      // Refresh in background without showing the full loading state again.
      unawaited(_loadTrending(showLoading: false));
      return;
    }

    await _loadTrending();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(_recentKey) ?? <String>[];
    if (!mounted) return;
    setState(() => _recentSearches = stored);
  }

  Future<void> _saveRecentSearch(String query) async {
    final cleaned = query.trim();
    if (cleaned.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final current = List<String>.from(_recentSearches);
    current.removeWhere((e) => e.toLowerCase() == cleaned.toLowerCase());
    current.insert(0, cleaned);
    final next = current.take(12).toList();

    await prefs.setStringList(_recentKey, next);
    if (!mounted) return;
    setState(() => _recentSearches = next);
  }

  Future<void> _clearRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_recentKey);
    if (!mounted) return;
    setState(() => _recentSearches = <String>[]);
  }

  Future<void> _removeRecentSearch(String query) async {
    final prefs = await SharedPreferences.getInstance();
    final next = _recentSearches
        .where((e) => e.toLowerCase() != query.toLowerCase())
        .toList();
    await prefs.setStringList(_recentKey, next);
    if (!mounted) return;
    setState(() => _recentSearches = next);
  }

  Future<void> _loadTrending({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _loadingTrending = true;
        _error = null;
      });
    } else {
      setState(() {
        _error = null;
      });
    }

    final repo = ref.read(businessRepositoryProvider);
    final res = await repo.searchAll(query: '', limit: 10);

    if (!mounted) return;

    if (res['success'] == true) {
      final trending =
          (res['trending'] as Map<String, dynamic>? ?? <String, dynamic>{});
      final trendingSearches = List<String>.from(
        (trending['searches'] as List<dynamic>? ?? <dynamic>[])
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty),
      );
      final trendingProducts = List<Map<String, dynamic>>.from(
        (trending['products'] as List<dynamic>? ?? <dynamic>[])
            .whereType<Map<String, dynamic>>(),
      );
      final trendingRestaurants = List<Map<String, dynamic>>.from(
        (trending['restaurants'] as List<dynamic>? ?? <dynamic>[])
            .whereType<Map<String, dynamic>>(),
      );

      _cachedTrendingAt = DateTime.now();
      _cachedTrendingSearches = List<String>.from(trendingSearches);
      _cachedTrendingProducts = List<Map<String, dynamic>>.from(
        trendingProducts,
      );
      _cachedTrendingRestaurants = List<Map<String, dynamic>>.from(
        trendingRestaurants,
      );

      setState(() {
        _trendingSearches = trendingSearches;
        _trendingProducts = trendingProducts;
        _trendingRestaurants = trendingRestaurants;
        _loadingTrending = false;
      });
    } else {
      setState(() {
        _loadingTrending = false;
        _error = 'search_page.load_suggestions_error'.tr();
      });
    }
  }

  void _onChanged(String value) {
    _debounce?.cancel();

    final bool nextArabic = _arabicChars.hasMatch(value);
    if (nextArabic != _isArabicInput) {
      setState(() => _isArabicInput = nextArabic);
    }

    if (value.trim().isEmpty) {
      setState(() {
        _error = null;
        _loadingResults = false;
        _products = <Map<String, dynamic>>[];
        _restaurants = <Map<String, dynamic>>[];
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 220), () {
      _runSearch(value.trim());
    });
  }

  Future<void> _runSearch(String q) async {
    final int rid = ++_requestId;

    setState(() {
      _loadingResults = true;
      _error = null;
    });

    final repo = ref.read(businessRepositoryProvider);
    final res = await repo.searchAll(query: q, limit: 12);

    if (!mounted || rid != _requestId) return;

    if (res['success'] == true) {
      final results =
          (res['results'] as Map<String, dynamic>? ?? <String, dynamic>{});
      setState(() {
        _products = List<Map<String, dynamic>>.from(
          (results['products'] as List<dynamic>? ?? <dynamic>[])
              .whereType<Map<String, dynamic>>(),
        );
        _restaurants = List<Map<String, dynamic>>.from(
          (results['restaurants'] as List<dynamic>? ?? <dynamic>[])
              .whereType<Map<String, dynamic>>(),
        );
        _loadingResults = false;
      });
      AppAnalytics.searchSubmit(
        query: q,
        productCount: _products.length,
        shopCount: _restaurants.length,
        surface: 'home',
      );
      await _saveRecentSearch(q);
    } else {
      setState(() {
        _loadingResults = false;
        _error = 'search_page.search_failed'.tr();
      });
      AppAnalytics.searchSubmit(
        query: q,
        productCount: 0,
        shopCount: 0,
        surface: 'home',
      );
    }
  }

  void _applySearch(String q) {
    _controller.text = q;
    _controller.selection = TextSelection.fromPosition(
      TextPosition(offset: _controller.text.length),
    );
    _onChanged(q);
    _focusNode.unfocus();
  }

  bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value > 0;
    if (value is String) {
      final v = value.trim().toLowerCase();
      return v == 'true' || v == '1' || v == 'yes';
    }
    return false;
  }

  String? _productOfferBadgeText(Map<String, dynamic> product) {
    final direct = product['offer_badge_text']?.toString().trim();
    if (direct != null && direct.isNotEmpty && direct.toLowerCase() != 'null') {
      return direct;
    }

    final offer = product['offer'];
    if (offer is Map<String, dynamic>) {
      final type = offer['type']?.toString().toLowerCase();
      final rawValue = offer['value'];
      final value = rawValue is num
          ? rawValue.toDouble()
          : double.tryParse(rawValue?.toString() ?? '');
      if (type == 'percent' && value != null && value > 0) {
        return '-${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}%';
      }
    }

    return null;
  }

  Map<int, String?> _ownerOfferBadgesFromProducts(List<Map<String, dynamic>> products) {
    final out = <int, String?>{};

    for (final p in products) {
      final hasOffer = _asBool(p['has_offer']);
      if (!hasOffer) continue;

      final owner = p['business_owner'];
      if (owner is! Map<String, dynamic>) continue;

      final ownerId = int.tryParse(owner['id']?.toString() ?? '');
      if (ownerId == null || ownerId <= 0) continue;

      final badge = _productOfferBadgeText(p);
      out.putIfAbsent(ownerId, () => badge);
    }

    return out;
  }

  Map<String, dynamic> _restaurantWithOfferFallback(Map<String, dynamic> data) {
    final normalized = Map<String, dynamic>.from(data);
    final ownerId = int.tryParse(normalized['id']?.toString() ?? '');
    if (ownerId == null || ownerId <= 0) return normalized;

    final sourceProducts = _query.isEmpty ? _trendingProducts : _products;
    final byOwner = _ownerOfferBadgesFromProducts(sourceProducts);

    if (!normalized.containsKey('has_active_offers') && byOwner.containsKey(ownerId)) {
      normalized['has_active_offers'] = true;
    }

    if ((!normalized.containsKey('offer_badge_text') ||
            normalized['offer_badge_text'] == null) &&
        byOwner[ownerId] != null) {
      normalized['offer_badge_text'] = byOwner[ownerId];
    }

    return normalized;
  }

  Future<void> _openRestaurantByMap(Map<String, dynamic> data) async {
    final normalized = _restaurantWithOfferFallback(data);
    final shop = Shop.fromJson(normalized);
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => shopUsesMarketHub(shop)
            ? UniqqueMarketPage(shop: shop)
            : RestaurantProfile(shop: shop, business: null),
      ),
    );
  }

  Future<void> _openRestaurantFromProduct(Map<String, dynamic> product) async {
    final owner = product['business_owner'];
    if (owner is! Map<String, dynamic>) return;

    final ownerId = int.tryParse(owner['id']?.toString() ?? '');
    if (ownerId == null || ownerId <= 0) return;

    final repo = ref.read(businessRepositoryProvider);
    final result = await repo.getBusinessById(ownerId);
    if (!mounted || result['success'] != true) return;

    final data = result['data'];
    if (data is! Map<String, dynamic>) return;

    final shop = Shop.fromJson(data);
    final productId = product['id']?.toString();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => shopUsesMarketHub(shop)
            ? UniqqueMarketPage(shop: shop, initialProduct: product)
            : RestaurantProfile(
                shop: shop,
                initialProductId: productId,
                business: null,
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool showDiscover = _query.isEmpty;

    return Scaffold(
      backgroundColor: greyBg,
      body: Column(
        children: [
          _buildTopBar(),
          Expanded(
            child: showDiscover ? _buildDiscoverView() : _buildResultsView(),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    final bool isArabicLanguage = context.locale.languageCode
        .toLowerCase()
        .startsWith('ar');

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [primaryYellow, accentYellow],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(25),
          bottomRight: Radius.circular(25),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: _text,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'search_page.search'.tr(),
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: _text,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _controller,
                focusNode: _focusNode,
                onChanged: _onChanged,
                textDirection: _isArabicInput
                    ? ui.TextDirection.rtl
                    : ui.TextDirection.ltr,
                textAlign: isArabicLanguage ? TextAlign.right : TextAlign.left,
                decoration: InputDecoration(
                  hintText: 'search_page.hint'.tr(),
                  prefixIcon: const Icon(Icons.search_rounded, color: _brand),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _controller.clear();
                            setState(() => _isArabicInput = false);
                            _onChanged('');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                  filled: true,
                  fillColor: const Color(0xFFF2F4F7),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: _brand.withOpacity(0.22)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _brand, width: 1.5),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiscoverView() {
    if (_loadingTrending) {
      return const _DiscoverSkeleton();
    }

    if (_error != null) {
      return _StateMessage(
        icon: Icons.wifi_off_rounded,
        title: _error!,
        actionText: 'common.retry'.tr(),
        onAction: _loadTrending,
      );
    }

    return RefreshIndicator(
      color: _brand,
      onRefresh: _loadTrending,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          if (_recentSearches.isNotEmpty) ...[
            _SectionTitle(
              title: 'search_page.recent_searches'.tr(),
              actionText: 'search_page.clear'.tr(),
              onAction: _clearRecentSearches,
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _recentSearches
                  .map(
                    (q) => _SearchChip(
                      label: q,
                      onTap: () => _applySearch(q),
                      onRemove: () => _removeRecentSearch(q),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 18),
          ],
          _SectionTitle(title: 'search_page.trending_searches'.tr()),
          if (_trendingSearches.isEmpty)
            Text(
              'search_page.no_suggestions'.tr(),
              style: const TextStyle(color: _muted),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _trendingSearches
                  .map(
                    (q) => _SearchChip(
                      label: q,
                      onTap: () => _applySearch(q),
                      highlighted: true,
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: 20),
          _SectionTitle(title: 'search_page.popular_restaurants'.tr()),
          ...() {
            final ownerOffers = _ownerOfferBadgesFromProducts(_trendingProducts);
            return _trendingRestaurants.map((r) {
              final ownerId = int.tryParse(r['id']?.toString() ?? '');
              final fallbackHasOffer =
                  ownerId != null && ownerOffers.containsKey(ownerId);
              final fallbackBadge = ownerId != null ? ownerOffers[ownerId] : null;

              return _RestaurantRow(
                item: r,
                onTap: () => _openRestaurantByMap(r),
                fallbackHasOffer: fallbackHasOffer,
                fallbackOfferBadgeText: fallbackBadge,
              );
            });
          }(),
          const SizedBox(height: 12),
          _SectionTitle(title: 'search_page.popular_products'.tr()),
          ..._trendingProducts.map(
            (p) => _ProductRow(
              item: p,
              onTap: () => _openRestaurantFromProduct(p),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsView() {
    if (_loadingResults) {
      return const _ResultsSkeleton();
    }

    if (_error != null) {
      return _StateMessage(
        icon: Icons.error_outline_rounded,
        title: _error!,
        actionText: 'common.retry'.tr(),
        onAction: () => _runSearch(_query),
      );
    }

    if (!_hasAnyResults) {
      return _StateMessage(
        icon: Icons.search_off_rounded,
        title: 'search_page.no_results_title'.tr(),
        subtitle: 'search_page.no_results_subtitle'.tr(),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        if (_products.isNotEmpty) ...[
          _SectionTitle(title: 'search_page.products'.tr()),
          ..._products.map(
            (p) => _ProductRow(
              item: p,
              onTap: () => _openRestaurantFromProduct(p),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_restaurants.isNotEmpty) ...[
          _SectionTitle(title: 'search_page.restaurants'.tr()),
          ...() {
            final ownerOffers = _ownerOfferBadgesFromProducts(_products);
            return _restaurants.map((r) {
              final ownerId = int.tryParse(r['id']?.toString() ?? '');
              final fallbackHasOffer =
                  ownerId != null && ownerOffers.containsKey(ownerId);
              final fallbackBadge = ownerId != null ? ownerOffers[ownerId] : null;

              return _RestaurantRow(
                item: r,
                onTap: () => _openRestaurantByMap(r),
                fallbackHasOffer: fallbackHasOffer,
                fallbackOfferBadgeText: fallbackBadge,
              );
            });
          }(),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.actionText, this.onAction});

  final String title;
  final String? actionText;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: _text,
            ),
          ),
          const Spacer(),
          if (actionText != null)
            TextButton(
              onPressed: onAction,
              child: Text(
                actionText!,
                style: const TextStyle(
                  color: _brandDark,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchChip extends StatelessWidget {
  const _SearchChip({
    required this.label,
    required this.onTap,
    this.highlighted = false,
    this.onRemove,
  });

  final String label;
  final VoidCallback onTap;
  final bool highlighted;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: highlighted
              ? const Color(0xFFFFF7D6)
              : const Color(0xFFF2F4F7),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: highlighted
                ? const Color(0xFFE9D86E)
                : const Color(0xFFE4E7EC),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              highlighted ? Icons.trending_up_rounded : Icons.history_rounded,
              size: 16,
              color: highlighted ? _brandDark : _muted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: highlighted ? _brandDark : _text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (!highlighted && onRemove != null) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onRemove,
                behavior: HitTestBehavior.opaque,
                child: Icon(Icons.close_rounded, size: 16, color: _muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RestaurantRow extends StatelessWidget {
  const _RestaurantRow({
    required this.item,
    required this.onTap,
    this.fallbackHasOffer = false,
    this.fallbackOfferBadgeText,
  });

  final Map<String, dynamic> item;
  final VoidCallback onTap;
  final bool fallbackHasOffer;
  final String? fallbackOfferBadgeText;

  bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value > 0;
    if (value is String) {
      final v = value.trim().toLowerCase();
      return v == 'true' || v == '1' || v == 'yes';
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final name =
        item['business_name']?.toString() ??
        'search_page.restaurant_fallback'.tr();
    final location = item['location']?.toString() ?? '';
    final rating = double.tryParse(item['rating']?.toString() ?? '0') ?? 0;
    final hasRating = rating > 0;
    final directHasOffer = _asBool(item['has_active_offers']);
    final directBadge = item['offer_badge_text']?.toString().trim();
    final hasOffer = directHasOffer || fallbackHasOffer;
    final badgeText = (directBadge != null &&
        directBadge.isNotEmpty &&
        directBadge.toLowerCase() != 'null')
      ? directBadge
      : fallbackOfferBadgeText;
    final image = (item['avatar']?.toString().isNotEmpty ?? false)
        ? item['avatar'].toString()
        : item['cover_image']?.toString() ?? '';

    return Card(
      color: _card,
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0.8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onTap: onTap,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: CustomNetworkImage(
            imageUrl: image,
            width: 54,
            height: 54,
            fit: BoxFit.cover,
          ),
        ),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700, color: _text),
        ),
        subtitle: Text(
          location.isEmpty ? 'search_page.tap_open_store'.tr() : location,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _muted),
        ),
        trailing: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
              if (hasRating)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7D6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    rating.toStringAsFixed(1),
                    style: const TextStyle(
                      color: _brandDark,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (hasOffer) ...[
                SizedBox(height: hasRating ? 6 : 0),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [primaryYellow, accentYellow],
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badgeText != null && badgeText.isNotEmpty
                        ? badgeText
                        : 'DISCOUNT',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}

class _ProductRow extends StatelessWidget {
  const _ProductRow({required this.item, required this.onTap});

  final Map<String, dynamic> item;
  final VoidCallback onTap;

  bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value > 0;
    if (value is String) {
      final v = value.trim().toLowerCase();
      return v == 'true' || v == '1' || v == 'yes';
    }
    return false;
  }

  String? _offerBadgeText() {
    final direct = item['offer_badge_text']?.toString().trim();
    if (direct != null && direct.isNotEmpty && direct.toLowerCase() != 'null') {
      return direct;
    }

    final offer = item['offer'];
    if (offer is Map<String, dynamic>) {
      final type = offer['type']?.toString().toLowerCase();
      final rawValue = offer['value'];
      final value = rawValue is num
          ? rawValue.toDouble()
          : double.tryParse(rawValue?.toString() ?? '');
      if (type == 'percent' && value != null && value > 0) {
        return '-${value.toStringAsFixed(value % 1 == 0 ? 0 : 1)}%';
      }
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final name =
        item['name']?.toString() ?? 'search_page.product_fallback'.tr();
    final image = item['image']?.toString() ?? '';
    final variablePrice = productIsVariablePrice(item);
    final price = double.tryParse(item['price']?.toString() ?? '0') ?? 0;
    final basePrice =
        double.tryParse(item['base_price']?.toString() ?? '') ?? price;
    final hasOffer = !variablePrice && _asBool(item['has_offer']);
    final badgeText = _offerBadgeText();
    final category = (item['category'] is Map<String, dynamic>)
        ? (item['category']['name']?.toString() ?? '')
        : '';
    final owner = (item['business_owner'] is Map<String, dynamic>)
        ? (item['business_owner']['business_name']?.toString() ?? '')
        : '';

    return Card(
      color: _card,
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0.8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onTap: onTap,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: CustomNetworkImage(
            imageUrl: image,
            width: 54,
            height: 54,
            fit: BoxFit.cover,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700, color: _text),
              ),
            ),
            if (hasOffer) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [primaryYellow, accentYellow],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badgeText ?? 'DISCOUNT',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          [
            if (category.isNotEmpty) category,
            if (owner.isNotEmpty) owner,
          ].join(' • '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _muted),
        ),
        trailing: variablePrice
            ? null
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (hasOffer && basePrice > price)
                    Text(
                      basePrice.mad,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 11,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  Text(
                    price > 0 ? price.mad : '-',
                    style: const TextStyle(
                      color: _brandDark,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ─── Skeleton helpers ────────────────────────────────────────────────────────

class _ShimmerBox extends StatelessWidget {
  const _ShimmerBox({required this.width, required this.height, this.radius = 8});

  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

Widget _shimmerWrap(Widget child) {
  return Shimmer.fromColors(
    baseColor: const Color(0xFFE4E7EC),
    highlightColor: const Color(0xFFF9FAFB),
    child: child,
  );
}

/// Skeleton for a single ListTile row (image + text lines + trailing).
class _RowSkeleton extends StatelessWidget {
  const _RowSkeleton();

  @override
  Widget build(BuildContext context) {
    return _shimmerWrap(
      Card(
        color: Colors.white,
        margin: const EdgeInsets.only(bottom: 10),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Row(
            children: [
              const _ShimmerBox(width: 54, height: 54, radius: 10),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _ShimmerBox(
                      width: MediaQuery.sizeOf(context).width * 0.45,
                      height: 14,
                    ),
                    const SizedBox(height: 6),
                    _ShimmerBox(
                      width: MediaQuery.sizeOf(context).width * 0.30,
                      height: 11,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const _ShimmerBox(width: 36, height: 26, radius: 10),
            ],
          ),
        ),
      ),
    );
  }
}

/// Skeleton for a section title bar.
class _TitleSkeleton extends StatelessWidget {
  const _TitleSkeleton({this.withAction = false});

  final bool withAction;

  @override
  Widget build(BuildContext context) {
    return _shimmerWrap(
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            const _ShimmerBox(width: 130, height: 14),
            const Spacer(),
            if (withAction) const _ShimmerBox(width: 50, height: 12),
          ],
        ),
      ),
    );
  }
}

/// Skeleton chip.
class _ChipSkeleton extends StatelessWidget {
  const _ChipSkeleton({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return _shimmerWrap(_ShimmerBox(width: width, height: 34, radius: 24));
  }
}

/// Full discover-view skeleton.
class _DiscoverSkeleton extends StatelessWidget {
  const _DiscoverSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      physics: const NeverScrollableScrollPhysics(),
      children: [
        // Recent searches section
        const _TitleSkeleton(withAction: true),
        _shimmerWrap(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _ChipSkeleton(width: 80),
              _ChipSkeleton(width: 110),
              _ChipSkeleton(width: 70),
              _ChipSkeleton(width: 95),
            ],
          ),
        ),
        const SizedBox(height: 18),
        // Trending searches
        const _TitleSkeleton(),
        _shimmerWrap(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _ChipSkeleton(width: 90),
              _ChipSkeleton(width: 65),
              _ChipSkeleton(width: 100),
              _ChipSkeleton(width: 75),
              _ChipSkeleton(width: 55),
            ],
          ),
        ),
        const SizedBox(height: 20),
        // Popular restaurants
        const _TitleSkeleton(),
        const _RowSkeleton(),
        const _RowSkeleton(),
        const _RowSkeleton(),
        const SizedBox(height: 8),
        // Popular products
        const _TitleSkeleton(),
        const _RowSkeleton(),
        const _RowSkeleton(),
        const _RowSkeleton(),
      ],
    );
  }
}

/// Skeleton for results view.
class _ResultsSkeleton extends StatelessWidget {
  const _ResultsSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      physics: const NeverScrollableScrollPhysics(),
      children: const [
        _TitleSkeleton(),
        _RowSkeleton(),
        _RowSkeleton(),
        _RowSkeleton(),
        SizedBox(height: 10),
        _TitleSkeleton(),
        _RowSkeleton(),
        _RowSkeleton(),
        _RowSkeleton(),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────

class _StateMessage extends StatelessWidget {
  const _StateMessage({
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionText,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionText;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 54, color: _muted),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _text,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _muted),
              ),
            ],
            if (actionText != null && onAction != null) ...[
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: onAction,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _brand,
                  foregroundColor: _text,
                ),
                child: Text(actionText!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
