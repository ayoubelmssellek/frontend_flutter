// lib/pages/restaurant_profile/restaurant_profile.dart
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/widgets/bussness_profile/cart_bottom_bar.dart';
import 'package:food_app/widgets/bussness_profile/restaurant_header.dart';
import 'package:food_app/widgets/bussness_profile/restaurant_info.dart';
import 'package:food_app/widgets/bussness_profile/product_modal.dart';
import 'package:food_app/widgets/bussness_profile/product_card.dart';
import 'package:food_app/providers/product_browse_layout_provider.dart';
import 'package:food_app/widgets/bussness_profile/product_browse_layout.dart';
import 'package:food_app/widgets/bussness_profile/market_catalog.dart';
import 'package:food_app/widgets/bussness_profile/uniqque_market_hub.dart';
import 'package:food_app/pages/restaurant_profile/market_category_browse_page.dart';
import 'package:food_app/pages/restaurant_profile/uniqque_market_department_page.dart';
import 'package:food_app/pages/restaurant_profile/uniqque_market_page.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';
import 'package:http/http.dart' as http;
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/system_inset.dart';
import 'package:food_app/theme/app_text_styles.dart';
import 'package:food_app/providers/age_verification_provider.dart';
import 'package:food_app/providers/cart/cart_complementary_provider.dart';
import 'package:food_app/widgets/age_gate_dialog.dart';
import 'package:food_app/utils/market_style.dart';
import 'package:food_app/services/active_route.dart';
import 'package:food_app/services/analytics_service.dart';
import 'package:food_app/utils/whole_dirham.dart';

class RestaurantProfile extends ConsumerStatefulWidget {
  final Shop shop;
  final String? initialProductId;
  /// Cart snapshot used when this product is not in the loaded menu list.
  final Map<String, dynamic>? initialProduct;
  final int? initialSection;
  final String? initialPackId;
  final bool initialOpenOffers;
  final Map<String, dynamic>? business;
  /// Opens the store already scrolled to this menu category.
  final String? initialCategory;

  const RestaurantProfile({
    super.key,
    required this.shop,
    this.initialProductId,
    this.initialProduct,
    this.initialSection,
    this.initialPackId,
    this.initialOpenOffers = false,
    this.business,
    this.initialCategory,
  });

  @override
  ConsumerState<RestaurantProfile> createState() =>
      _RestaurantProfilePageState();
}

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class _RestaurantProfilePageState extends ConsumerState<RestaurantProfile>
    with TickerProviderStateMixin {
  static const String _offersFilterKey = '__offers__';

  // CHANGED: Use TickerProviderStateMixin instead of SingleTickerProviderStateMixin
  late final AnimationController _animationController;
  late final Animation<double> _fadeAnimation;
  final ScrollController _scrollController = ScrollController();
  final ScrollController _categoryChipsController = ScrollController();
  String _selectedCategory = 'All';
  List<dynamic> _products = [];
  bool _hasOpenedInitialModal = false;
  bool _hasOpenedInitialPackModal = false;
  bool _hasAppliedInitialOffersFilter = false;
  bool _hasHandledInitialDeepLink = false;
  int _activeSection = 0; // 0=Products/All, 1=Packs
  bool _isProgrammaticCategoryScroll = false;
  bool _categorySyncScheduled = false;
  int _categoryScrollGen = 0;
  final Map<String, GlobalKey> _categorySectionKeys = {};
  /// Marks the top of the products list (for scroll-offset math).
  final GlobalKey _productsAnchorKey = GlobalKey();
  /// Sticky yellow bar + category chips (measured for pin offset).
  final GlobalKey _stickyHeaderKey = GlobalKey();
  /// Only used by the sticky chip row (never the in-body duplicate).
  final Map<String, GlobalKey> _stickyChipKeys = {};

  List<dynamic> _packs = [];
  List<dynamic> _offers = [];

  bool get _storeHasOffers => _offers.isNotEmpty;
  bool get _storeHasPacks => _packs.isNotEmpty;

  // Animation for fixed header
  late AnimationController _headerAnimationController;
  late Animation<double> _headerOpacityAnimation;
  late Animation<Offset> _headerSlideAnimation;

  late final bool _handoffToMarketPage;

  bool get _opensProductOrPack =>
      (widget.initialProductId ?? '').trim().isNotEmpty ||
      (widget.initialPackId ?? '').trim().isNotEmpty ||
      widget.initialOpenOffers;

  String get _routeId => ActiveRoute.store(
        storeId: widget.shop.id,
        productId: widget.initialProductId,
        packId: widget.initialPackId,
        offers: widget.initialOpenOffers,
      );

  @override
  void initState() {
    super.initState();
    _handoffToMarketPage =
        shopUsesMarketHub(widget.shop) && !_opensProductOrPack;
    if (_handoffToMarketPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            settings: RouteSettings(
              name: ActiveRoute.store(storeId: widget.shop.id),
            ),
            builder: (_) => UniqqueMarketPage(shop: widget.shop),
          ),
        );
      });
    } else {
      ActiveRoute.enter(_routeId);
    }
    _activeSection = widget.initialSection == 1 ? 1 : 0;

    // Main content fade animation
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );
    _animationController.forward();

    // Header animation controller
    _headerAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _headerOpacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _headerAnimationController,
        curve: Curves.easeInOut,
      ),
    );

    _headerSlideAnimation =
        Tween<Offset>(begin: const Offset(0.0, -1.0), end: Offset.zero).animate(
          CurvedAnimation(
            parent: _headerAnimationController,
            curve: Curves.easeOut,
          ),
        );

    // Add scroll listener to detect when to show fixed header
    _scrollController.addListener(_handleScroll);

    // Age-restricted shops: enter freely; products stay locked until confirmed.
    if (widget.shop.requiresAgeVerification) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(hydrateAgeVerifiedProvider(ref));
      });
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppAnalytics.storeView(
        shopId: widget.shop.id,
        shopName: widget.shop.name,
        businessType: widget.shop.businessType,
        isOpen: widget.shop.isOpen,
        source: widget.initialProductId != null
            ? 'deeplink_product'
            : (widget.initialPackId != null ? 'deeplink_pack' : 'profile'),
      );
      AppAnalytics.logScreenView('store_profile');
    });
  }

  void _handleScroll() {
    final shouldShowFixedHeader = _scrollController.offset > 200;
    final isAnimatingOrComplete =
        _headerAnimationController.status == AnimationStatus.forward ||
        _headerAnimationController.status == AnimationStatus.completed;
    if (shouldShowFixedHeader && !isAnimatingOrComplete) {
      _headerAnimationController.forward();
    } else if (!shouldShowFixedHeader && isAnimatingOrComplete) {
      _headerAnimationController.reverse();
    }

    _scheduleSelectedCategorySync();
  }

  void _scheduleSelectedCategorySync() {
    if (_categorySyncScheduled || _isProgrammaticCategoryScroll) return;
    _categorySyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _categorySyncScheduled = false;
      _syncSelectedCategoryWithScroll();
    });
  }

  void _syncSelectedCategoryWithScroll() {
    if (!mounted || _isProgrammaticCategoryScroll) return;
    if (_selectedCategory == _offersFilterKey) return;
    if (_activeSection != 0) return;
    if (!_scrollController.hasClients) return;
    // Market catalog uses pill → grid (not scroll-sync highlight), otherwise
    // scrolling a rail would leave "All" overview mid-gesture.
    if (isMarketCatalog(_products, shop: widget.shop)) return;

    final media = MediaQuery.of(context);
    final probeY = media.padding.top +
        kToolbarHeight +
        (_headerAnimationController.value > 0.5 ? 88 : 24);

    // Walk categories in the SAME order as the product sections / chip row.
    final ordered = _categoryOrderFromProducts(_products);
    String? activeCategory;
    double bestTop = double.negativeInfinity;

    for (final category in ordered) {
      final key = _categorySectionKeys[category];
      final ctx = key?.currentContext;
      if (ctx == null || !ctx.mounted) continue;
      final box = ctx.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;

      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= probeY && top >= bestTop) {
        bestTop = top;
        activeCategory = category;
      }
    }

    if (_scrollController.offset < 180) {
      activeCategory = 'All';
    }

    if (activeCategory == null || activeCategory == _selectedCategory) return;

    final selected = activeCategory;
    setState(() => _selectedCategory = selected);
    // Wait for the red (selected) chip to rebuild at full width, then center it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollActiveChipIntoView(selected);
    });
  }

  void _scrollActiveChipIntoView(String category) {
    if (!_categoryChipsController.hasClients) return;

    final key = _stickyChipKeys[category];
    final ctx = key?.currentContext;
    if (ctx != null && ctx.mounted) {
      final chipBox = ctx.findRenderObject();
      if (chipBox is RenderBox && chipBox.attached && chipBox.hasSize) {
        try {
          // Scroll ONLY the horizontal chips list (not the vertical page).
          final viewport = RenderAbstractViewport.maybeOf(chipBox);
          if (viewport != null) {
            final revealed = viewport.getOffsetToReveal(chipBox, 0.5);
            final max = _categoryChipsController.position.maxScrollExtent;
            final target = revealed.offset.clamp(0.0, max);
            _categoryChipsController.animateTo(
              target,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOut,
            );
            return;
          }
        } catch (_) {}
      }
    }

    // Fallback before sticky chips mount: estimate from label length.
    final categories = _getCategories(_products);
    final index = categories.indexOf(category);
    if (index < 0) return;

    double offset = 0;
    for (var i = 0; i < index; i++) {
      offset += _estimateChipWidth(categories[i]);
    }
    final viewportW = _categoryChipsController.position.viewportDimension;
    final chipW = _estimateChipWidth(category);
    final target = (offset - (viewportW - chipW) / 2)
        .clamp(0.0, _categoryChipsController.position.maxScrollExtent);

    _categoryChipsController.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  double _estimateChipWidth(String category) {
    if (category == _offersFilterKey) return 120;
    if (category == 'All') return 72;
    // padding 32 + ~7.5px per character at fontSize 14 + margin 8
    return (32 + category.length * 7.5 + 8).clamp(72.0, 220.0);
  }

  /// Sticky app bar + category chips height (Uber Eats–style pin offset).
  double _stickyCategoryInset({required double forTargetOffset}) {
    // Sticky chrome only stays up once you've scrolled past the hero (~200).
    if (forTargetOffset <= 180) return 0;
    final measured = _stickyHeaderKey.currentContext?.findRenderObject();
    if (measured is RenderBox && measured.hasSize && measured.size.height > 0) {
      return measured.size.height;
    }
    return MediaQuery.paddingOf(context).top + kToolbarHeight + 52;
  }

  double? _productsListStartOffset() {
    final ctx = _productsAnchorKey.currentContext;
    if (ctx == null || !ctx.mounted) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.attached) return null;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return null;
    try {
      return viewport.getOffsetToReveal(box, 0.0).offset;
    } catch (_) {
      return null;
    }
  }

  /// Absolute scroll offset so [category] header sits just under the sticky bar.
  /// Same approach big apps use: measure once, one animateTo — never ensureVisible.
  double? _measuredScrollOffsetForCategory(String category) {
    final ctx = _categorySectionKeys[category]?.currentContext;
    if (ctx == null || !ctx.mounted) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return null;
    try {
      final revealTop = viewport.getOffsetToReveal(box, 0.0).offset;
      final inset = _stickyCategoryInset(forTargetOffset: revealTop);
      return revealTop - inset;
    } catch (_) {
      return null;
    }
  }

  /// Approximate Y offset of [category] within the products sliver (fallback).
  double _estimateCategoryOffsetInList(String category) {
    const headerH = 52.0;
    const productH = 116.0;
    const spacerH = 16.0;

    final filtered = _getFilteredProducts(_products);
    final grouped = _groupProductsByCategory(filtered);
    double offset = 0;
    for (final entry in grouped.entries) {
      if (entry.key == category) return offset;
      offset += headerH + entry.value.length * productH + spacerH;
    }
    return offset;
  }

  Duration _scrollDurationForDistance(double distance) {
    // Distance-scaled timing (Deliveroo / Uber Eats feel): short hops are snappy,
    // long jumps still finish under ~0.5s without a sluggish easeInOut start.
    final ms = (220 + distance * 0.38).round().clamp(240, 480);
    return Duration(milliseconds: ms);
  }

  Future<void> _animateMainScrollTo(double rawTarget) async {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final target = rawTarget.clamp(0.0, max);
    final from = _scrollController.offset;
    if ((target - from).abs() < 1.0) return;

    // Kill any in-flight ballistic / prior animate so reverse hops don't fight.
    if (_scrollController.position.isScrollingNotifier.value) {
      _scrollController.jumpTo(from);
    }

    await _scrollController.animateTo(
      target,
      duration: _scrollDurationForDistance((target - from).abs()),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _scrollToCategorySection(String category) async {
    if (!_scrollController.hasClients) return;

    // Uber Eats / Deliveroo pattern: measure section → one animateTo.
    // No ensureVisible (fights sticky chrome, especially when scrolling back).
    final gen = ++_categoryScrollGen;
    _isProgrammaticCategoryScroll = true;
    try {
      if (category == 'All') {
        await _animateMainScrollTo(0);
        return;
      }

      var target = _measuredScrollOffsetForCategory(category);
      if (target == null) {
        final listStart = _productsListStartOffset() ?? 380.0;
        final rough = listStart + _estimateCategoryOffsetInList(category);
        target = rough - _stickyCategoryInset(forTargetOffset: rough);
      }

      await _animateMainScrollTo(target);
      if (!mounted || gen != _categoryScrollGen) return;

      // Silent micro-correct after sticky bar layout settles (no 2nd animation).
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          gen != _categoryScrollGen ||
          !_scrollController.hasClients) {
        return;
      }
      final refined = _measuredScrollOffsetForCategory(category);
      if (refined != null) {
        final max = _scrollController.position.maxScrollExtent;
        final corrected = refined.clamp(0.0, max);
        if ((corrected - _scrollController.offset).abs() > 8) {
          _scrollController.jumpTo(corrected);
        }
      }
    } catch (_) {
      // Section may have been disposed mid-scroll; ignore.
    } finally {
      if (gen == _categoryScrollGen) {
        await Future<void>.delayed(const Duration(milliseconds: 40));
        if (mounted && gen == _categoryScrollGen) {
          _isProgrammaticCategoryScroll = false;
        }
      }
    }
  }

  void _onCategoryChanged(String category) {
    final market = isMarketCatalog(_products, shop: widget.shop);
    setState(() => _selectedCategory = category);
    // Center the selected chip in the horizontal chip row only.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollActiveChipIntoView(category);
      Future<void>.delayed(const Duration(milliseconds: 240), () {
        if (!mounted) return;
        _scrollActiveChipIntoView(category);
      });
    });

    // Market: filter products in place — do not scroll the page.
    if (market) return;

    // Offers keeps filter mode; other chips scroll to that section in the full list.
    if (category != _offersFilterKey) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _scrollToCategorySection(category);
      });
    }
  }

  void _openMarketCategoryBrowse(
    String category, {
    bool openSearch = false,
  }) {
    final products = _getNonExtraProducts(_products)
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .toList();

    if (isUniqqueMarketStore(widget.shop)) {
      if (openSearch) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => UniqqueMarketGlobalSearchPage(
              shop: widget.shop,
              products: products,
            ),
          ),
        );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => UniqqueMarketDepartmentPage(
            shop: widget.shop,
            departmentName: category,
            products: const [],
          ),
        ),
      );
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MarketCategoryBrowsePage(
          shop: widget.shop,
          products: products,
          initialCategory: category,
          offersKey: _offersFilterKey,
          initialSearchOpen: openSearch,
        ),
      ),
    );
  }

  void _openUniqqueMarketSearch() {
    _openMarketCategoryBrowse('All', openSearch: true);
  }

  Map<String, dynamic>? _productById(String productId) {
    Map<String, dynamic>? match(Map<String, dynamic> map) {
      if (map['id']?.toString() == productId) return map;
      return null;
    }

    for (final p in _products) {
      if (p is! Map) continue;
      final map = Map<String, dynamic>.from(p);
      final found = match(map);
      if (found != null) return found;
      final children = map['child_products'];
      if (children is! List) continue;
      for (final child in children) {
        if (child is! Map) continue;
        final childMap = Map<String, dynamic>.from(child);
        if (childMap['id']?.toString() != productId) continue;
        childMap['product_name'] ??= childMap['name'];
        return childMap;
      }
    }
    return null;
  }

  Future<void> _openProductModal(String productId) async {
    final product = _productById(productId) ??
        (widget.initialProduct == null
            ? null
            : Map<String, dynamic>.from(widget.initialProduct!));

    if (product == null || !mounted) return;

    if (widget.shop.requiresAgeVerification &&
        !ref.read(ageVerifiedProvider)) {
      final ok = await ensureAgeVerified(context, ref: ref);
      if (!ok || !mounted) return;
    }

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          ProductModal(product: product, shop: widget.shop),
    );
  }

  String _buildStoreShareUrl() {
    return 'https://uniqque.app/open/${widget.shop.id}';
  }

  String _buildPackShareUrl(String packId) {
    return 'https://uniqque.app/open/${widget.shop.id}/pack/$packId';
  }

  String? _pickNonEmptyString(Iterable<dynamic> values) {
    for (final value in values) {
      final text = value?.toString().trim();
      if (text != null && text.isNotEmpty) {
        return text;
      }
    }
    return null;
  }

  String? _pickFromMap(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final text = map[key]?.toString().trim();
      if (text != null && text.isNotEmpty) return text;
    }
    return null;
  }

  List<String> _resolveStoreShareImageCandidates() {
    final candidates = <String>[];

    void addCandidate(dynamic value) {
      final text = value?.toString().trim();
      if (text == null ||
          text.isEmpty ||
          text.toLowerCase() == 'null' ||
          text.toLowerCase() == 'undefined')
        return;
      final resolved = text.startsWith('http')
          ? text
          : ImageHelper.getImageUrl(text);
      if (!candidates.contains(resolved)) {
        candidates.add(resolved);
      }
    }

    // 1. Shop model fields
    addCandidate(widget.shop.coverImage);
    addCandidate(widget.shop.avatarImage);

    // 2. Raw business payload — all common image keys
    if (widget.business != null) {
      addCandidate(widget.business!['cover_image']);
      addCandidate(widget.business!['avatar']);
      addCandidate(widget.business!['image']);
      addCandidate(widget.business!['logo']);
      addCandidate(widget.business!['cover']);
      addCandidate(widget.business!['profile_image']);
    }

    // 3. Fallback: first pack image
    for (final entry in _packs) {
      if (entry is! Map) continue;
      final img = _resolvePackOfferImage(Map<String, dynamic>.from(entry));
      if (img != null && !candidates.contains(img)) {
        candidates.add(img);
      }
      if (candidates.length >= 5) break;
    }

    // 4. Fallback: first product image
    for (final entry in _products) {
      if (entry is! Map) continue;
      final map = Map<String, dynamic>.from(entry);
      addCandidate(map['image'] ?? map['product_image']);
      if (candidates.length >= 6) break;
    }

    return candidates;
  }

  Future<XFile?> _downloadFirstAvailableImage({
    required List<String> rawPaths,
    required String fallbackName,
  }) async {
    for (final rawPath in rawPaths) {
      final file = await _downloadShareImage(
        rawPath: rawPath,
        fallbackName: fallbackName,
      );
      if (file != null) {
        return file;
      }
    }
    return null;
  }

  Future<XFile?> _downloadShareImage({
    required String? rawPath,
    required String fallbackName,
  }) async {
    final normalized = rawPath?.trim();
    if (normalized == null || normalized.isEmpty) {
      return null;
    }

    try {
      final imageUrl = ImageHelper.getImageUrl(normalized);
      final uri = Uri.tryParse(imageUrl);
      if (uri == null) {
        return null;
      }

      final response = await http.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final bytes = response.bodyBytes;
      if (bytes.isEmpty) {
        return null;
      }

      final mime =
          response.headers['content-type']
                  ?.split(';')
                  .first
                  .trim()
                  .isNotEmpty ==
              true
          ? response.headers['content-type']!.split(';').first.trim()
          : 'image/jpeg';

      final file = XFile.fromData(
        Uint8List.fromList(bytes),
        mimeType: mime,
        name: fallbackName,
      );
      return file;
    } catch (_) {
      return null;
    }
  }

  Future<void> _shareStore() async {
    final shareUrl = _buildStoreShareUrl();
    final shareText = '${widget.shop.name}\n$shareUrl';
    final candidates = _resolveStoreShareImageCandidates();
    final sharePositionOrigin = _sharePositionOrigin();

    final imageFile = await _downloadFirstAvailableImage(
      rawPaths: candidates,
      fallbackName: 'store_${widget.shop.id}.jpg',
    );

    if (imageFile != null) {
      await Share.shareXFiles(
        [imageFile],
        text: shareText,
        subject: widget.shop.name,
        sharePositionOrigin: sharePositionOrigin,
      );
      return;
    }

    await Share.share(
      shareText,
      subject: widget.shop.name,
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  Future<void> _sharePack(Map<String, dynamic> pack) async {
    final packId = (pack['id'] ?? pack['pack_id'])?.toString() ?? '';
    if (packId.isEmpty) return;

    final packName =
        (pack['pack_name'] ?? pack['name'] ?? _tr('common.pack', 'Pack'))
            .toString();
    final shareUrl = _buildPackShareUrl(packId);
    final shareText = '$packName\n${widget.shop.name}\n$shareUrl';
    final sharePositionOrigin = _sharePositionOrigin();

    final imageFile = await _downloadShareImage(
      rawPath: _resolvePackOfferImage(pack),
      fallbackName: 'pack_${widget.shop.id}_$packId.jpg',
    );

    if (imageFile != null) {
      await Share.shareXFiles(
        [imageFile],
        text: shareText,
        subject: packName,
        sharePositionOrigin: sharePositionOrigin,
      );
      return;
    }

    await Share.share(
      shareText,
      subject: packName,
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  Rect _sharePositionOrigin() {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox &&
        renderObject.hasSize &&
        renderObject.size.width > 0 &&
        renderObject.size.height > 0) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }

    final fallbackSize = MediaQuery.maybeOf(context)?.size ?? const Size(1, 1);
    return Rect.fromLTWH(fallbackSize.width / 2, fallbackSize.height / 2, 1, 1);
  }

  @override
  void dispose() {
    ActiveRoute.leave(_routeId);
    _animationController.dispose();
    _scrollController.dispose();
    _categoryChipsController.dispose();
    _headerAnimationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_handoffToMarketPage) {
      return const Scaffold(
        backgroundColor: AppColors.pageBg,
        body: SizedBox.shrink(),
      );
    }
    // Keep provider in sync for locked product cards.
    ref.watch(ageVerifiedProvider);
    // Prefetch checkout "You might also like" while browsing / adding in-store.
    ref.watch(cartComplementaryPrefetchBinderProvider);

    final productsAsync = ref.watch(
      businessProductsProvider(widget.shop.id.toString()),
    );
    final packsAsync = ref.watch(
      businessPacksProvider(widget.shop.id.toString()),
    );
    final offersAsync = ref.watch(
      businessActiveOffersProvider(widget.shop.id.toString()),
    );

    final packsResult = packsAsync.asData?.value;
    final List<dynamic> packs =
        (packsResult != null &&
            packsResult['success'] == true &&
            packsResult['data'] is List)
        ? (packsResult['data'] as List<dynamic>)
        : <dynamic>[];

    final offersResult = offersAsync.asData?.value;
    final List<dynamic> offers =
        (offersResult != null &&
            offersResult['success'] == true &&
            offersResult['data'] is List)
        ? (offersResult['data'] as List<dynamic>)
        : <dynamic>[];

    return Scaffold(
      backgroundColor: greyBg,
      body: Stack(
        children: [
          productsAsync.when(
            loading: () => _buildSkeletonLoading(),
            error: (e, _) => _buildErrorState(e.toString()),
            data: (result) {
              if (result['success'] != true) {
                return _buildErrorState(
                  _tr(
                    "home_page.restaurant_home_page.error",
                    "Failed to load products.",
                  ),
                );
              }
              final products = result['data'] as List<dynamic>;
              _products = products;
              _packs = packs;
              _offers = offers;
              if (_selectedCategory == _offersFilterKey &&
                  _offerProductCount(products) == 0 &&
                  !_storeHasOffers) {
                _selectedCategory = 'All';
              }

              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted || _hasHandledInitialDeepLink) return;

                if (widget.initialProductId != null &&
                    widget.initialProductId!.isNotEmpty &&
                    !_hasOpenedInitialModal) {
                  _hasHandledInitialDeepLink = true;
                  _hasOpenedInitialModal = true;
                  _openProductModal(widget.initialProductId!);
                  return;
                }

                if (widget.initialOpenOffers &&
                    !_hasAppliedInitialOffersFilter) {
                  _hasHandledInitialDeepLink = true;
                  _hasAppliedInitialOffersFilter = true;
                  if (_offerProductCount(products) > 0 || _storeHasOffers) {
                    setState(() => _selectedCategory = _offersFilterKey);
                  }
                  return;
                }

                final initialCategory = widget.initialCategory?.trim() ?? '';
                if (initialCategory.isNotEmpty) {
                  _hasHandledInitialDeepLink = true;
                  String? match;
                  for (final name in _getCategories(products)) {
                    if (name.toLowerCase() == initialCategory.toLowerCase()) {
                      match = name;
                      break;
                    }
                  }
                  if (match != null && match != 'All') {
                    _onCategoryChanged(match);
                  }
                  return;
                }

                final packId = widget.initialPackId;
                if (packId != null &&
                    packId.isNotEmpty &&
                    !_hasOpenedInitialPackModal) {
                  if (!packsAsync.hasValue && !packsAsync.hasError) return;
                  _hasHandledInitialDeepLink = true;
                  Map<String, dynamic>? targetPack;
                  for (final p in packs) {
                    if (p is! Map) continue;
                    final map = Map<String, dynamic>.from(p);
                    final id = (map['id'] ?? map['pack_id'])?.toString();
                    if (id == packId) {
                      targetPack = map;
                      break;
                    }
                  }
                  if (targetPack != null) {
                    _hasOpenedInitialPackModal = true;
                    _showPackDetails(targetPack);
                  }
                  return;
                }

                _hasHandledInitialDeepLink = true;
              });

              return FadeTransition(
                opacity: _fadeAnimation,
                child: _buildContent(products, packs, offers),
              );
            },
          ),

          // Fixed Header with Categories that appears on scroll with animation
          AnimatedBuilder(
            animation: _headerAnimationController,
            builder: (context, child) {
              if (_headerAnimationController.value == 0.0) {
                return const SizedBox.shrink();
              }
              return SlideTransition(
                position: _headerSlideAnimation,
                child: FadeTransition(
                  opacity: _headerOpacityAnimation,
                  child: _buildFixedHeaderWithCategories(),
                ),
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: CartBottomBar(shop: widget.shop.toJson()),
    );
  }

  Widget _buildFixedHeaderWithCategories() {
    final categories = _getCategories(_products);

    return Material(
      key: _stickyHeaderKey,
      elevation: 8,
      color: primaryYellow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Main fixed header
          Container(
            height: kToolbarHeight + MediaQuery.of(context).padding.top,
            padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [primaryYellow, accentYellow],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(
              children: [
                // Back arrow
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: black),
                  onPressed: () => Navigator.pop(context),
                ),

                // Centered title
                Expanded(
                  child: Center(
                    child: Text(
                      widget.shop.name,
                      style: AppTextStyles.cairo(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: black,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),

                IconButton(
                  tooltip: _tr('common.share', 'Share'),
                  icon: const Icon(Icons.share, color: black),
                  onPressed: _shareStore,
                ),
              ],
            ),
          ),

          if (_activeSection == 0 || (!_storeHasOffers && !_storeHasPacks))
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: Colors.grey.shade200, width: 1),
                ),
              ),
              child: isMarketCatalog(_products, shop: widget.shop)
                  ? MarketCategoryPills(
                      categories: categories,
                      selected: _selectedCategory,
                      onSelected: _onCategoryChanged,
                      controller: _categoryChipsController,
                      chipKeys: _stickyChipKeys,
                      offersKey: _offersFilterKey,
                    )
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _tr('common.categories', 'Categories'),
                            style: AppTextStyles.cairo(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey.shade800,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _buildCategoryChips(
                            categories,
                            attachController: true,
                          ),
                        ],
                      ),
                    ),
            ),
        ],
      ),
    );
  }

  Widget _buildSkeletonLoading() {
    return Column(
      children: [
        RestaurantHeader(
          shop: widget.shop,
          showHeader: true,
          onShare: _shareStore,
        ),
        RestaurantInfo(
          shop: widget.shop,
          showHeader: true,
          activeOffers: const <Map<String, dynamic>>[],
        ),
        _buildCategoriesSkeleton(),
        Expanded(child: _buildProductsSkeleton()),
      ],
    );
  }

  Widget _buildCategoriesSkeleton() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 100,
            height: 16,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: 5,
              itemBuilder: (context, index) => Container(
                width: 80,
                height: 36,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductsSkeleton() {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 100),
      itemCount: 8,
      itemBuilder: (context, index) => Container(
        margin: const EdgeInsets.all(16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.grey.shade200,
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 150,
                    height: 18,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 100,
                    height: 12,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: 80,
                    height: 20,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(4),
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

  Widget _buildErrorState(String error) {
    return Column(
      children: [
        RestaurantHeader(
          shop: widget.shop,
          showHeader: true,
          onShare: _shareStore,
        ),
        RestaurantInfo(
          shop: widget.shop,
          showHeader: true,
          activeOffers: const <Map<String, dynamic>>[],
        ),
        Expanded(
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 64,
                  color: Colors.grey.shade400,
                ),
                const SizedBox(height: 16),
                Text(
                  _tr(
                    "home_page.restaurant_home_page.something_wrong",
                    "Oops! Something went wrong",
                  ),
                  style: TextStyle(fontSize: 18, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 8),
                Text(
                  error,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey.shade500),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () {
                    ref.invalidate(
                      businessProductsProvider(widget.shop.id.toString()),
                    );
                    ref.invalidate(
                      businessPacksProvider(widget.shop.id.toString()),
                    );
                    ref.invalidate(
                      businessActiveOffersProvider(widget.shop.id.toString()),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary, // secondaryRed
                    foregroundColor: Colors.white,
                  ),
                  child: Text(
                    _tr(
                      "home_page.restaurant_home_page.try_again",
                      "Try Again",
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent(
    List<dynamic> products,
    List<dynamic> packs,
    List<dynamic> offers,
  ) {
    final hasPacks = packs.isNotEmpty;

    // Reset active section if packs are no longer available.
    // Keep the packs tab while a cart or deep-link pack is still loading.
    final waitingForInitialPack = widget.initialPackId != null &&
        widget.initialPackId!.isNotEmpty &&
        !_hasHandledInitialDeepLink;
    if (_activeSection == 1 && !hasPacks && !waitingForInitialPack) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _activeSection = 0);
      });
    }

    return CustomScrollView(
      controller: _scrollController,
      physics: const ClampingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      // Keep nearby category sections mounted so chip → section scroll works.
      cacheExtent: 1200,
      slivers: [
        // Header Section
        SliverToBoxAdapter(
          child: Column(
            children: [
              RestaurantHeader(
                shop: widget.shop,
                showHeader: true,
                onShare: _shareStore,
                onSearch: isUniqqueMarketStore(widget.shop)
                    ? _openUniqqueMarketSearch
                    : null,
              ),
              RestaurantInfo(
                shop: widget.shop,
                showHeader: true,
                activeOffers: offers
                    .whereType<Map>()
                    .map((entry) => Map<String, dynamic>.from(entry))
                    .toList(),
              ),
            ],
          ),
        ),

        // Section tabs — only shown when there are packs
        if (hasPacks)
          SliverToBoxAdapter(child: _buildSectionsRow(hasPacks: hasPacks)),

        // Market catalog (Carrefour/Marjane-style) — header untouched above.
        if (_activeSection == 0 && isMarketCatalog(products, shop: widget.shop)) ...[
          ..._buildMarketCatalogSlivers(products),
        ] else if (_activeSection == 0) ...[
          SliverToBoxAdapter(child: _buildCategoriesContent(products)),
          SliverToBoxAdapter(
            child: SizedBox(height: 0, key: _productsAnchorKey),
          ),
          ..._buildProductCategorySlivers(products),
        ],

        // Section 2: Packs only
        if (_activeSection == 1)
          SliverToBoxAdapter(child: _buildPacksSection(packs)),

        const SliverToBoxAdapter(child: SizedBox(height: 14)),
      ],
    );
  }

  List<Widget> _buildMarketCatalogSlivers(List<dynamic> products) {
    final categories = _getCategories(products);
    final filtered = _getFilteredProducts(products);
    final grouped = _groupProductsByCategory(filtered);
    final showOverview = _selectedCategory == 'All';
    final uniqqueHub = isUniqqueMarketStore(widget.shop);

    final typedGrouped = <String, List<Map<String, dynamic>>>{};
    for (final e in grouped.entries) {
      typedGrouped[e.key] = e.value
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    }

    // Uniqque Market: Fantastic-style category hub only (no pills / rails).
    if (uniqqueHub && showOverview) {
      return [
        SliverToBoxAdapter(
          child: Container(
            color: Colors.white,
            child: UniqqueMarketHub(
              hubs: [
                for (final e in grouped.entries)
                  {
                    'name': e.key,
                    'image': () {
                      for (final p in e.value) {
                        if (p is! Map) continue;
                        final url =
                            (p['product_image'] ?? p['image'])?.toString() ??
                                '';
                        if (url.isNotEmpty) return url;
                      }
                      return null;
                    }(),
                  },
              ],
              onCategoryTap: _openMarketCategoryBrowse,
            ),
          ),
        ),
      ];
    }

    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
          child: Column(
            children: [
              MarketCategoryPills(
                categories: categories,
                selected: _selectedCategory,
                onSelected: _onCategoryChanged,
                offersKey: _offersFilterKey,
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: ProductBrowseLayoutToggle(
                    fallback: ProductBrowseLayout.grid,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ];

    if (_selectedCategory == _offersFilterKey) {
      final offerProducts = filtered
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
      slivers.add(
        SliverToBoxAdapter(
          child: Container(
            color: Colors.white,
            child: MarketProductGrid(
              title: _tr('common.offers', 'Offers'),
              products: offerProducts,
              shop: widget.shop,
            ),
          ),
        ),
      );
      return slivers;
    }

    if (showOverview) {
      slivers.add(
        SliverToBoxAdapter(
          child: Container(
            color: Colors.white,
            child: MarketShopByCategoryGrid(
              grouped: grouped,
              onCategoryTap: _openMarketCategoryBrowse,
            ),
          ),
        ),
      );

      final keep = typedGrouped.keys.toSet();
      _categorySectionKeys.removeWhere((k, _) => !keep.contains(k));

      for (final entry in typedGrouped.entries) {
        final sectionKey =
            _categorySectionKeys.putIfAbsent(entry.key, GlobalKey.new);
        slivers.add(
          SliverToBoxAdapter(
            child: KeyedSubtree(
              key: sectionKey,
              child: Container(
                color: Colors.white,
                child: MarketCategoryRail(
                  title: entry.key,
                  products: entry.value,
                  shop: widget.shop,
                  onSeeAll: () => _openMarketCategoryBrowse(entry.key),
                ),
              ),
            ),
          ),
        );
      }
    } else {
      final list = typedGrouped[_selectedCategory] ??
          filtered
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .where((p) {
                if (_isMarketStore) {
                  return _marketHubKeyOf(p) == _selectedCategory;
                }
                return (p['category_name']?.toString() ?? 'Other') ==
                    _selectedCategory;
              })
              .toList();
      final sectionKey =
          _categorySectionKeys.putIfAbsent(_selectedCategory, GlobalKey.new);
      slivers.add(
        SliverToBoxAdapter(
          child: KeyedSubtree(
            key: sectionKey,
            child: Container(
              color: Colors.white,
              child: MarketProductGrid(
                title: _selectedCategory,
                products: list,
                shop: widget.shop,
              ),
            ),
          ),
        ),
      );
    }

    slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 24)));
    return slivers;
  }

  Widget _buildSectionsRow({required bool hasPacks}) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(
        children: [
          _buildSectionTab(
            index: 0,
            label: _tr('common.products', 'Products'),
            icon: Icons.grid_view_rounded,
          ),
          if (hasPacks) ...[
            const SizedBox(width: 8),
            _buildSectionTab(
              index: 1,
              label: _tr('common.packs', 'Packs'),
              icon: Icons.inventory_2_rounded,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionTab({
    required int index,
    required String label,
    required IconData icon,
  }) {
    final selected = _activeSection == index;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() {
            _activeSection = index;
            if (_activeSection == 0) {
              _selectedCategory = 'All';
            }
          });
        },
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 42,
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.primary : Colors.grey.shade300,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : Colors.grey.shade700,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOffersSection(List<dynamic> offers) {
    final typedOffers = offers
        .whereType<Map>()
        .map((entry) => Map<String, dynamic>.from(entry))
        .toList();

    if (typedOffers.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: Text(
            _tr('common.no_offers', 'No offers available right now'),
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: typedOffers
            .map(
              (offer) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildOfferCard(offer),
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildOfferCard(Map<String, dynamic> offer) {
    final offerName = (offer['name'] ?? _tr('common.offers', 'Offer'))
        .toString();
    final offerType = (offer['type'] ?? '').toString();
    final offerValue = double.tryParse(offer['value']?.toString() ?? '0') ?? 0;
    final targets = offer['targets'] is List
        ? offer['targets'] as List
        : const [];

    String subtitle;
    if (offerType == 'percent') {
      subtitle =
          '${offerValue.toStringAsFixed(0)}% ${_tr('common.discount', 'discount')}';
    } else if (offerType == 'fixed') {
      subtitle =
          '${offerValue.mad} ${_tr('common.currency', 'DH')} ${_tr('common.discount', 'discount')}';
    } else {
      subtitle = offerType.isNotEmpty
          ? offerType
          : _tr('common.special_offer', 'Special offer');
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primary.withOpacity(0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.10),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.local_offer_rounded,
                color: AppColors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    offerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            if (targets.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${targets.length} ${_tr('common.items', 'items')}',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoriesContent(List<dynamic> products) {
    final categories = _getCategories(products);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.shade100,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _tr('common.categories', 'Categories'),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
              const ProductBrowseLayoutToggle(),
            ],
          ),
          const SizedBox(height: 12),
          // No ScrollController here — sticky header owns it (one controller
          // cannot attach to two ListViews; that caused render-tree crashes).
          _buildCategoryChips(categories),
        ],
      ),
    );
  }

  Widget _buildPacksSection(List<dynamic> packs) {
    final typedPacks = packs
        .whereType<Map>()
        .map((p) => Map<String, dynamic>.from(p))
        .toList();

    if (typedPacks.isEmpty) {
      return const SizedBox.shrink();
    }

    if ((widget.initialPackId ?? '').isNotEmpty) {
      typedPacks.sort((a, b) {
        final aMatch = _isInitialPack(a);
        final bMatch = _isInitialPack(b);
        if (aMatch == bMatch) return 0;
        return aMatch ? -1 : 1;
      });
    }

    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 18,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _tr('common.packs', 'Packs'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1A1A1A),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${typedPacks.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...typedPacks.map(
            (pack) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildPackCard(pack, highlight: _isInitialPack(pack)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPackCard(Map<String, dynamic> pack, {bool highlight = false}) {
    final cartService = ref.watch(cartServiceProvider);
    final isBusinessOpen = widget.shop.isOpen;

    final packId = (pack['id'] ?? pack['pack_id'])?.toString() ?? '';
    if (packId.isEmpty) return const SizedBox.shrink();

    final businessOwnerId = (pack['business_owner_id'] ?? widget.shop.id)
        .toString();
    final uniqueKey = 'pack_${packId}_$businessOwnerId';
    final qty = cartService.getPackQuantity(packId, businessOwnerId);
    final effectiveQty = qty > 0 ? qty : 1;

    final packName = (pack['pack_name'] ?? pack['name'] ?? 'Pack').toString();
    final finalPrice =
        double.tryParse(
          (pack['pack_price'] ?? pack['final_price'] ?? pack['price'])
                  ?.toString() ??
              '0',
        ) ??
        0.0;
    final basePrice =
        double.tryParse(
          (pack['base_price'] ?? pack['pack_price'] ?? pack['price'])
                  ?.toString() ??
              '0',
        ) ??
        0.0;
    final hasOffer = basePrice > finalPrice;
    final displayedFinalPrice = finalPrice * effectiveQty;
    final displayedBasePrice = basePrice * effectiveQty;
    final discountPct = hasOffer && basePrice > 0
        ? (((basePrice - finalPrice) / basePrice) * 100).round()
        : 0;
    final rawItems = (pack['items'] ?? pack['products'] ?? pack['pack_items']);
    final itemCount = rawItems is List ? rawItems.length : 0;
    final offerImage = _resolvePackOfferImage(pack);

    Future<void> addPack() async {
      final payload = {
        ...pack,
        'business_owner_id': pack['business_owner_id'] ?? widget.shop.id,
        'business_name': widget.shop.name,
        'restaurantName': widget.shop.name,
        'shop_avatar': widget.shop.avatarImage,
        'shop_cover': widget.shop.coverImage,
        'shop_rating': widget.shop.rating,
        'shop_description': widget.shop.description,
        'shop_location': widget.shop.location,
        'shop_phone': widget.shop.phone,
        'business_type': widget.shop.businessType,
        'opening_time': widget.shop.openingTime,
        'closing_time': widget.shop.closingTime,
      };
      await cartService.addPackItem(payload, quantity: 1);
      if (mounted) setState(() {});
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: highlight
            ? Border.all(color: AppColors.primary, width: 1.4)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.grey.shade100,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showPackDetails(pack),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  height: 176,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: const Color(0xFFF8F2E6),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: offerImage != null
                        ? CustomNetworkImage(
                            imageUrl: offerImage,
                            fit: BoxFit.cover,
                            placeholder: 'default',
                            errorBuilder: (_, __, ___) =>
                                _buildPackImageFallback(),
                          )
                        : _buildPackImageFallback(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        packName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1A1A1A),
                        ),
                      ),
                    ),
                    if (hasOffer)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '-$discountPct%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$itemCount ${_tr('common.items', 'items')}',
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${displayedFinalPrice.mad} ${_tr('common.currency', 'DH')}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: AppColors.primary,
                            ),
                          ),
                          if (hasOffer)
                            Text(
                              '${displayedBasePrice.mad} ${_tr('common.currency', 'DH')}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    qty > 0
                        ? Row(
                            children: [
                              _qtyButton(
                                Icons.remove,
                                isBusinessOpen
                                    ? () async {
                                        await cartService.decreaseQuantity(
                                          uniqueKey,
                                        );
                                        if (mounted) setState(() {});
                                      }
                                    : null,
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                child: Text(
                                  '$qty',
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              _qtyButton(
                                Icons.add,
                                isBusinessOpen
                                    ? () async {
                                        await cartService.increaseQuantity(
                                          uniqueKey,
                                        );
                                        if (mounted) setState(() {});
                                      }
                                    : null,
                              ),
                            ],
                          )
                        : Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: isBusinessOpen
                                  ? AppColors.primary
                                  : Colors.grey.shade300,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: IconButton(
                              icon: Icon(
                                Icons.add,
                                size: 18,
                                color: isBusinessOpen
                                    ? Colors.white
                                    : Colors.grey.shade500,
                              ),
                              onPressed: isBusinessOpen ? addPack : null,
                              padding: EdgeInsets.zero,
                            ),
                          ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPackDetails(Map<String, dynamic> pack) {
    final cartService = ref.read(cartServiceProvider);
    final isBusinessOpen = widget.shop.isOpen;
    final packId = (pack['id'] ?? pack['pack_id'])?.toString() ?? '';
    if (packId.isEmpty) return;

    final businessOwnerId = (pack['business_owner_id'] ?? widget.shop.id)
        .toString();
    final uniqueKey = 'pack_${packId}_$businessOwnerId';
    final packName = (pack['pack_name'] ?? pack['name'] ?? 'Pack').toString();
    final description = (pack['description'] ?? '').toString();
    final finalPrice =
        double.tryParse(
          (pack['pack_price'] ?? pack['final_price'] ?? pack['price'])
                  ?.toString() ??
              '0',
        ) ??
        0.0;
    final basePrice =
        double.tryParse(
          (pack['base_price'] ?? pack['pack_price'] ?? pack['price'])
                  ?.toString() ??
              '0',
        ) ??
        0.0;
    final hasOffer = basePrice > finalPrice;
    final discountPct = hasOffer && basePrice > 0
        ? (((basePrice - finalPrice) / basePrice) * 100).round()
        : 0;
    final itemsRaw = (pack['items'] ?? pack['products'] ?? pack['pack_items']);
    final items = itemsRaw is List ? itemsRaw : const [];
    final offerImage = _resolvePackOfferImage(pack);
    Future<void> sharePack() async {
      await _sharePack(pack);
    }

    Future<void> addPack() async {
      final payload = {
        ...pack,
        'business_owner_id': pack['business_owner_id'] ?? widget.shop.id,
        'business_name': widget.shop.name,
        'restaurantName': widget.shop.name,
        'shop_avatar': widget.shop.avatarImage,
        'shop_cover': widget.shop.coverImage,
        'shop_rating': widget.shop.rating,
        'shop_description': widget.shop.description,
        'shop_location': widget.shop.location,
        'shop_phone': widget.shop.phone,
        'business_type': widget.shop.businessType,
        'opening_time': widget.shop.openingTime,
        'closing_time': widget.shop.closingTime,
      };
      await cartService.addPackItem(payload, quantity: 1);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (context) => SingleChildScrollView(
        child: StatefulBuilder(
          builder: (context, setSheetState) {
            final qty = cartService.getPackQuantity(packId, businessOwnerId);
            final effectiveQty = qty > 0 ? qty : 1;
            final displayedFinalPrice = finalPrice * effectiveQty;
            final displayedBasePrice = basePrice * effectiveQty;
            return Container(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + systemNavInset(context),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Pack image
                  if (offerImage != null && offerImage.isNotEmpty)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: CustomNetworkImage(
                        imageUrl: offerImage,
                        height: 160,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        placeholder: 'default',
                        errorBuilder: (_, __, ___) => Container(
                          height: 160,
                          color: const Color(0xFFF8F2E6),
                          child: const Center(
                            child: Icon(
                              Icons.inventory_2_rounded,
                              size: 40,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      height: 160,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8F2E6),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.inventory_2_rounded,
                          size: 40,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  // Pack name
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              packName,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              '${items.length} ${_tr('common.items', 'items')}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: sharePack,
                        icon: const Icon(Icons.share, size: 20),
                        tooltip: _tr('common.share', 'Share'),
                      ),
                      if (hasOffer)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '-$discountPct%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        '${displayedFinalPrice.mad} ${_tr('common.currency', 'DH')}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (hasOffer)
                        Text(
                          '${displayedBasePrice.mad} ${_tr('common.currency', 'DH')}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      description,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                        height: 1.5,
                      ),
                    ),
                  ],
                  if (items.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      _tr('common.pack_contains', 'What this pack contains'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ...items.map<Widget>((item) {
                      if (item is! Map) return const SizedBox.shrink();
                      final listing = item['listing'] is Map
                          ? item['listing'] as Map
                          : null;
                      final product = listing?['product'] is Map
                          ? listing!['product'] as Map
                          : null;
                      final name =
                          (product?['name'] ??
                                  item['product_name'] ??
                                  item['name'] ??
                                  _tr('common.item', 'Item'))
                              .toString();
                      final image =
                          (product?['image'] ??
                                  item['product_image'] ??
                                  item['image'])
                              ?.toString();
                      final imageUrl = ImageHelper.getImageUrl(image);
                      final qtyItem = (item['quantity'] ?? 1).toString();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF5D3),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: imageUrl.isNotEmpty
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.network(
                                        imageUrl,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                              Icons.fastfood_rounded,
                                              color: AppColors.primary,
                                              size: 18,
                                            ),
                                      ),
                                    )
                                  : const Icon(
                                      Icons.fastfood_rounded,
                                      color: AppColors.primary,
                                      size: 18,
                                    ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                name,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              'x$qtyItem',
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: qty > 0
                        ? Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${finalPrice.mad} ${_tr('common.currency', 'DH')}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.primary,
                                  ),
                                ),
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.remove,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                      onPressed: () {
                                        cartService.decreaseQuantity(uniqueKey);
                                        setSheetState(() {});
                                        if (mounted) setState(() {});
                                      },
                                      padding: const EdgeInsets.all(2),
                                      constraints: const BoxConstraints(),
                                    ),
                                    Text(
                                      '$qty',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.add,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                      onPressed: isBusinessOpen
                                          ? () {
                                              cartService.increaseQuantity(
                                                uniqueKey,
                                              );
                                              setSheetState(() {});
                                              if (mounted) setState(() {});
                                            }
                                          : null,
                                      padding: const EdgeInsets.all(2),
                                      constraints: const BoxConstraints(),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ElevatedButton.icon(
                            icon: const Icon(Icons.add_shopping_cart, size: 16),
                            label: Text(
                              _tr('common.add_to_cart', 'Add to cart'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              disabledBackgroundColor: AppColors.surfaceStrong,
                              disabledForegroundColor: AppColors.muted,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            onPressed: isBusinessOpen
                                ? () async {
                                    await addPack();
                                    setSheetState(() {});
                                    if (mounted) setState(() {});
                                  }
                                : null,
                          ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _qtyButton(IconData icon, VoidCallback? onTap) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: enabled ? AppColors.primary : Colors.grey.shade300,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(
          icon,
          size: 16,
          color: enabled ? Colors.white : Colors.grey.shade500,
        ),
      ),
    );
  }

  Widget _buildPackImageFallback() {
    return Container(
      color: const Color(0xFFF8F2E6),
      child: const Center(
        child: Icon(
          Icons.inventory_2_rounded,
          size: 42,
          color: AppColors.primary,
        ),
      ),
    );
  }

  bool _isInitialPack(Map<String, dynamic> pack) {
    final target = widget.initialPackId;
    if (target == null || target.isEmpty) return false;
    final id = (pack['id'] ?? pack['pack_id'])?.toString();
    return id == target;
  }

  Widget _buildCategoryChips(
    List<String> categories, {
    bool attachController = false,
  }) {
    if (attachController) {
      final keep = categories.toSet();
      _stickyChipKeys.removeWhere((k, _) => !keep.contains(k));
    }

    return SizedBox(
      height: 40,
      child: ListView.builder(
        controller: attachController ? _categoryChipsController : null,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: categories.length,
        itemBuilder: (context, index) {
          final cat = categories[index];
          final sel = _selectedCategory == cat;
          final isOffers = cat == _offersFilterKey;
          final productOfferCount = isOffers ? _offerProductCount(_products) : 0;
          final offerBadgeCount =
              productOfferCount > 0 ? productOfferCount : _offers.length;

          Widget chip;

          // Special design for Offers chip
          if (isOffers) {
            chip = Container(
              margin: const EdgeInsets.only(right: 8),
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => _onCategoryChanged(cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 280),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(22),
                      gradient: sel
                          ? LinearGradient(
                              colors: [
                                AppColors.primary,
                                AppColors.primary,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : null,
                      color: sel ? null : Colors.transparent,
                      border: Border.all(
                        color: sel
                            ? AppColors.primary
                            : Colors.grey.shade300,
                        width: 1.5,
                      ),
                      boxShadow: sel
                          ? [
                              BoxShadow(
                                color: AppColors.primary.withOpacity(0.35),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ]
                          : [],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.local_offer_rounded,
                          size: 16,
                          color: sel ? Colors.white : Colors.grey.shade700,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _tr('common.offers', 'Offers'),
                          style: TextStyle(
                            color: sel ? Colors.white : Colors.grey.shade700,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            letterSpacing: 0.3,
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Badge with offer count
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: sel
                                ? Colors.white.withOpacity(0.25)
                                : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            offerBadgeCount.toString(),
                            style: TextStyle(
                              color: sel ? Colors.white : Colors.grey.shade700,
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          } else {
            // Regular category chip — only the active (scrolled/tapped) one is red
            chip = Container(
              margin: const EdgeInsets.only(right: 8),
              child: Material(
                color: sel ? AppColors.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _onCategoryChanged(cat),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: sel
                            ? AppColors.primary
                            : Colors.grey.shade300,
                        width: 1.5,
                      ),
                      color: sel ? AppColors.primary : Colors.transparent,
                    ),
                    child: Text(
                      cat == 'All'
                          ? _tr('common.all_categories', 'All')
                          : cat,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: TextStyle(
                        color: sel ? Colors.white : Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          // Keys only on sticky row — avoids duplicate GlobalKey crashes.
          if (!attachController) return chip;
          final chipKey = _stickyChipKeys.putIfAbsent(cat, GlobalKey.new);
          return KeyedSubtree(key: chipKey, child: chip);
        },
      ),
    );
  }

  // Add this method to filter out extra products
  List<dynamic> _getNonExtraProducts(List<dynamic> products) {
    // Filter out all products with 'extra' category (case insensitive)
    return products.where((p) {
      final category = p['category_name']?.toString() ?? '';
      final lowerCategory = category.toLowerCase();
      final isExtra =
          lowerCategory == 'extra' || lowerCategory.contains('extra');
      return !isExtra;
    }).toList();
  }

  /// Market browse hub: parent category when set, else leaf (same as MarketCategoryBrowsePage).
  String _marketHubKeyOf(dynamic product) {
    if (product is! Map) return 'Other';
    final parent = (product['parent_category_name']?.toString() ?? '').trim();
    if (parent.isNotEmpty) return parent;
    final leaf = (product['category_name']?.toString() ?? '').trim();
    return leaf.isEmpty ? 'Other' : leaf;
  }

  bool get _isMarketStore =>
      isMarketCatalog(_products, shop: widget.shop);

  /// First-seen category order from products — must match scroll sections.
  /// Restaurants: leaf category_name. Market: parent hub when present.
  List<String> _categoryOrderFromProducts(List<dynamic> products) {
    final ordered = <String>[];
    final seen = <String>{};
    final useHub = isMarketCatalog(products, shop: widget.shop);
    for (final product in _getNonExtraProducts(products)) {
      final name = useHub
          ? _marketHubKeyOf(product)
          : (product['category_name']?.toString() ?? 'Other');
      if (seen.add(name)) ordered.add(name);
    }
    return ordered;
  }

  // Update the _getCategories method to filter out Extra
  List<String> _getCategories(List<dynamic> products) {
    final categories = <String>['All'];
    // Show Offers when products have discounts OR the store has active offer campaigns.
    if (_offerProductCount(products) > 0 || _storeHasOffers) {
      categories.add(_offersFilterKey);
    }
    categories.addAll(_categoryOrderFromProducts(products));
    return categories;
  }

  int _offerProductCount(List<dynamic> products) {
    return _getNonExtraProducts(products).where(_productHasOffer).length;
  }

  // Also update _getFilteredProducts to filter out extra products
  List<dynamic> _getFilteredProducts(List<dynamic> products) {
    // First filter out extra products
    final nonExtraProducts = _getNonExtraProducts(products);

    // Only Offers chip filters the list. Other chips scroll+highlight.
    if (_selectedCategory == _offersFilterKey) {
      return nonExtraProducts.where(_productHasOffer).toList();
    }

    return nonExtraProducts;
  }

  bool _productHasOffer(dynamic product) {
    if (product is! Map) return false;

    // Prefer explicit API offer flags from the catalog payload.
    final hasOfferFlag = product['has_offer'];
    if (hasOfferFlag is bool) return hasOfferFlag;
    if (hasOfferFlag is num) return hasOfferFlag != 0;
    if (hasOfferFlag is String) {
      final normalized = hasOfferFlag.toLowerCase().trim();
      if (normalized == '1' || normalized == 'true' || normalized == 'yes') {
        return true;
      }
      if (normalized == '0' || normalized == 'false' || normalized == 'no') {
        return false;
      }
    }

    final discountAmount =
        double.tryParse(product['discount_amount']?.toString() ?? '0') ?? 0;
    if (discountAmount > 0) return true;

    final appliedOfferId = product['applied_offer_id'];
    if (appliedOfferId != null) {
      final id = appliedOfferId.toString().trim();
      if (id.isNotEmpty && id != '0' && id.toLowerCase() != 'null') {
        return true;
      }
    }

    return false;
  }

  // Update _groupProductsByCategory to filter out extra products
  Map<String, List<dynamic>> _groupProductsByCategory(List<dynamic> products) {
    final nonExtraProducts = _getNonExtraProducts(products);
    final useHub = isMarketCatalog(products, shop: widget.shop);
    final order = _categoryOrderFromProducts(products);
    final grouped = <String, List<dynamic>>{
      for (final c in order) c: <dynamic>[],
    };

    for (final p in nonExtraProducts) {
      final c = useHub
          ? _marketHubKeyOf(p)
          : (p['category_name']?.toString() ?? 'Other');
      grouped.putIfAbsent(c, () => <dynamic>[]).add(p);
    }
    grouped.removeWhere((_, items) => items.isEmpty);
    return grouped;
  }

  Widget _buildProductCategorySection(String category, List<dynamic> products) {
    final sectionTitle = category == _offersFilterKey
        ? _tr('common.offers', 'Offers')
        : category;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: category == _selectedCategory
                      ? AppColors.primary
                      : Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                sectionTitle,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: category == _selectedCategory
                      ? AppColors.primary
                      : Colors.black87,
                ),
              ),
              const Spacer(),
              Text(
                '${products.length} ${_tr('common.items', 'items')}',
                style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
        ProductBrowseProducts(
          products: products,
          shop: widget.shop,
          activeOffers: _offers,
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  /// One SliverToBoxAdapter per category so every section is mounted and
  /// chip taps can always Scrollable.ensureVisible to it.
  List<Widget> _buildProductCategorySlivers(List<dynamic> products) {
    final filtered = _getFilteredProducts(products);

    if (_selectedCategory == _offersFilterKey) {
      final sectionLabel = _tr('common.offers', 'Offers');
      final sectionKey =
          _categorySectionKeys.putIfAbsent(_offersFilterKey, GlobalKey.new);
      return [
        SliverToBoxAdapter(
          child: KeyedSubtree(
            key: sectionKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCategoryHeader(
                  sectionLabel,
                  filtered.length,
                  isActive: true,
                ),
                ProductBrowseProducts(
                  products: filtered,
                  shop: widget.shop,
                  activeOffers: _offers,
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ];
    }

    final grouped = _groupProductsByCategory(filtered);
    final keep = grouped.keys.toSet();
    _categorySectionKeys.removeWhere((k, _) => !keep.contains(k));

    return [
      for (final entry in grouped.entries)
        SliverToBoxAdapter(
          child: KeyedSubtree(
            key: _categorySectionKeys.putIfAbsent(entry.key, GlobalKey.new),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildCategoryHeader(
                  entry.key,
                  entry.value.length,
                  isActive: _selectedCategory != 'All' &&
                      _selectedCategory == entry.key,
                ),
                ProductBrowseProducts(
                  products: entry.value,
                  shop: widget.shop,
                  activeOffers: _offers,
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
    ];
  }

  /// Header row for a category section (extracted from _buildProductCategorySection).
  Widget _buildCategoryHeader(String label, int count, {bool isActive = false}) {
    final accent = isActive ? AppColors.primary : Colors.grey.shade400;
    final titleColor = isActive ? AppColors.primary : Colors.black87;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 4,
            height: 20,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: titleColor,
              ),
            ),
          ),
          Text(
            '$count ${_tr('common.items', 'items')}',
            style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  bool _hasOfferProduct(dynamic product) {
    if (product is! Map) return false;
    final dynamic flag = product['has_offer'];
    if (flag is bool) return flag;
    if (flag is num) return flag != 0;
    if (flag is String) {
      final normalized = flag.toLowerCase().trim();
      return normalized == '1' || normalized == 'true' || normalized == 'yes';
    }
    final discount =
        double.tryParse(product['discount_amount']?.toString() ?? '0') ?? 0.0;
    return discount > 0;
  }

  Widget _buildOfferProductCard(dynamic product) {
    if (product is! Map<String, dynamic>) {
      return ProductCard(
        product: product,
        shop: widget.shop,
        activeOffers: _offers,
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.primary.withOpacity(0.35),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.1),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: const BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(12),
                bottomRight: Radius.circular(12),
              ),
            ),
            child: Text(
              _tr('common.offers', 'Offer'),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: ProductCard(
              product: product,
              shop: widget.shop,
              activeOffers: _offers,
            ),
          ),
        ],
      ),
    );
  }

  String? _resolvePackOfferImage(Map<String, dynamic> pack) {
    String? pick(dynamic value) {
      final text = value?.toString().trim();
      if (text == null || text.isEmpty) return null;
      final resolved = ImageHelper.getImageUrl(text);
      return ImageHelper.isValidUrl(resolved) ? resolved : null;
    }

    final offer = pack['offer'];
    if (offer is Map) {
      final nested = pick(
        offer['image'] ?? offer['offer_image'] ?? offer['promo_image'],
      );
      if (nested != null) return nested;
    }

    return pick(
      pack['image'] ??
          pack['offer_image'] ??
          pack['promo_image'] ??
          pack['pack_offer_image'] ??
          pack['pack_image'],
    );
  }
}
