import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/widgets/home_page/ShopCard.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';


class CategoryDetailsPage extends ConsumerStatefulWidget {
  final String categoryName;
  final int businessTypeId;
  final Color categoryColor;
  final int? initialSubcategoryId;

  const CategoryDetailsPage({
    super.key,
    required this.categoryName,
    required this.businessTypeId,
    required this.categoryColor,
    this.initialSubcategoryId,
  });

  @override
  ConsumerState<CategoryDetailsPage> createState() =>
      _CategoryDetailsPageState();
}

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class _CategoryDetailsPageState extends ConsumerState<CategoryDetailsPage> {
  int? _selectedSubcategoryId;
  final ScrollController _shopsScrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  /// When true: hide app bar + subcategory chips; keep search pinned.
  bool _chromeCollapsed = false;

  static const double _collapseScrollThreshold = 12;

  @override
  void initState() {
    super.initState();
    // Optional deep-link filter; otherwise show all shops for this type.
    if (widget.initialSubcategoryId != null &&
        widget.initialSubcategoryId! > 0) {
      _selectedSubcategoryId = widget.initialSubcategoryId;
    }
    _shopsScrollController.addListener(_onShopsScroll);
    _searchController.addListener(() {
      final q = _searchController.text.trim();
      if (q == _searchQuery) return;
      setState(() => _searchQuery = q);
    });
  }

  @override
  void dispose() {
    _shopsScrollController.removeListener(_onShopsScroll);
    _shopsScrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onShopsScroll() {
    if (!_shopsScrollController.hasClients) return;

    final pos = _shopsScrollController.position;
    final collapsed = pos.pixels > _collapseScrollThreshold;
    if (collapsed != _chromeCollapsed) {
      setState(() => _chromeCollapsed = collapsed);
    }

    if (pos.pixels < pos.maxScrollExtent - 200) return;

    final selectedId = _selectedSubcategoryId;
    if (selectedId == null) {
      ref
          .read(
            ownersByTypeProvider(
              OwnersByTypeArgs(typeId: widget.businessTypeId),
            ).notifier,
          )
          .loadMore();
      return;
    }

    ref
        .read(
          ownersBySubcategoryProvider(
            OwnersBySubcategoryArgs(
              typeId: widget.businessTypeId,
              subcategoryId: selectedId,
            ),
          ).notifier,
        )
        .loadMore();
  }

  void _selectSubcategoryFilter(int? id) {
    setState(() => _selectedSubcategoryId = id);
  }

  SubcategoriesByTypeArgs _subcategoriesArgs() {
    return SubcategoriesByTypeArgs(
      typeId: widget.businessTypeId,
      languageCode: context.locale.languageCode,
    );
  }

  void _navigateToShopPage(BuildContext context, Shop shop) {
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RestaurantProfile(shop: shop, business: null),
      ),
    );
  }

  List<Shop> _filterShopsBySearch(List<Shop> shops) {
    final q = _searchQuery.toLowerCase();
    if (q.isEmpty) return shops;
    return shops
        .where((s) => s.name.toLowerCase().contains(q))
        .toList();
  }

  // âœ… ADDED: Translate category name
  String _translateCategoryName(String categoryName) {
    final lowerName = categoryName.toLowerCase();

    // Your specific categories
    if (lowerName.contains('restaurant') ||
        lowerName.contains('food') ||
        lowerName.contains('meal')) {
      return _tr('categories.restaurants', 'Ù…Ø·Ø§Ø¹Ù…');
    } else if (lowerName.contains('shop') ||
        lowerName.contains('store') ||
        lowerName.contains('boutique')) {
      return _tr('categories.shop', 'Ù…ØªØ¬Ø±');
    } else if (lowerName.contains('electronic') ||
        lowerName.contains('electronics') ||
        lowerName.contains('tech')) {
      return _tr('categories.electronics', 'Ø¥Ù„ÙƒØªØ±ÙˆÙ†ÙŠØ§Øª');
    } else if (lowerName.contains('supermarket') ||
        lowerName.contains('grocery') ||
        lowerName.contains('groceries')) {
      return _tr('categories.supermarket', 'Ø³ÙˆØ¨Ø±Ù…Ø§Ø±ÙƒØª');
    } else if (lowerName.contains('gift') || lowerName.contains('present')) {
      return _tr('categories.gifts', 'Ù‡Ø¯Ø§ÙŠØ§');
    } else if (lowerName.contains('para') ||
        lowerName.contains('parapharmacy') ||
        lowerName.contains('beauty') ||
        lowerName.contains('beuty') ||
        lowerName.contains('cosmetic')) {
      return _tr('categories.parapharmacy_beauty', ' ØµØ­Ø© ÙˆØ¬Ù…Ø§Ù„  ');
    } else {
      // If no specific translation, return original name
      return categoryName;
    }
  }

  _PageVisualTheme _pageVisualTheme() {
    final name = widget.categoryName.toLowerCase();

    if (name.contains('restaurant') ||
        name.contains('food') ||
        name.contains('meal')) {
      return const _PageVisualTheme(
        backgroundColors: [Color(0xFFFFF4E8), Color(0xFFFFE2CF)],
        appBarColors: [AppColors.primary, AppColors.primaryActive],
        accentIcon: Icons.restaurant_menu_rounded,
      );
    }

    if (name.contains('cafe') || name.contains('coffee')) {
      return const _PageVisualTheme(
        backgroundColors: [Color(0xFFFFF7EF), Color(0xFFEBD8C3)],
        appBarColors: [AppColors.primary, AppColors.primaryActive],
        accentIcon: Icons.coffee_rounded,
      );
    }

    if (name.contains('supermarket') || name.contains('grocery')) {
      return const _PageVisualTheme(
        backgroundColors: [Color(0xFFF0FBEF), Color(0xFFD7F1D5)],
        appBarColors: [AppColors.primary, AppColors.primaryActive],
        accentIcon: Icons.local_grocery_store_rounded,
      );
    }

    if (name.contains('electronic') ||
        name.contains('electronics') ||
        name.contains('tech')) {
      return const _PageVisualTheme(
        backgroundColors: [Color(0xFFF0F6FF), Color(0xFFD9E8FF)],
        appBarColors: [AppColors.primary, AppColors.primaryActive],
        accentIcon: Icons.devices_rounded,
      );
    }

    if (name.contains('beauty') ||
        name.contains('cosmetic') ||
        name.contains('para')) {
      return const _PageVisualTheme(
        backgroundColors: [Color(0xFFFFF1F5), Color(0xFFFFDEEA)],
        appBarColors: [AppColors.primary, AppColors.primaryActive],
        accentIcon: Icons.spa_rounded,
      );
    }

    if (name.contains('gift') || name.contains('present')) {
      return const _PageVisualTheme(
        backgroundColors: [Color(0xFFFFF9EC), Color(0xFFFBE8B8)],
        appBarColors: [AppColors.primary, AppColors.primaryActive],
        accentIcon: Icons.card_giftcard_rounded,
      );
    }

    return const _PageVisualTheme(
      backgroundColors: [Color(0xFFF7F7F7), Color(0xFFEAEAEA)],
      appBarColors: [AppColors.primary, AppColors.primaryActive],
      accentIcon: Icons.storefront_rounded,
    );
  }

  List<IconData> _backgroundPatternIcons(_PageVisualTheme theme) {
    if (theme.accentIcon == Icons.restaurant_menu_rounded) {
      return const [
        Icons.restaurant_menu_rounded,
        Icons.ramen_dining_rounded,
        Icons.set_meal_rounded,
        Icons.lunch_dining_rounded,
        Icons.fastfood_rounded,
        Icons.local_pizza_rounded,
        Icons.kebab_dining_rounded,
        Icons.emoji_food_beverage_rounded,
      ];
    }
    if (theme.accentIcon == Icons.coffee_rounded) {
      return const [
        Icons.coffee_rounded,
        Icons.emoji_food_beverage_rounded,
        Icons.icecream_rounded,
        Icons.cake_rounded,
        Icons.bakery_dining_rounded,
        Icons.breakfast_dining_rounded,
      ];
    }
    if (theme.accentIcon == Icons.local_grocery_store_rounded) {
      return const [
        Icons.local_grocery_store_rounded,
        Icons.shopping_basket_rounded,
        Icons.egg_alt_rounded,
        Icons.local_drink_rounded,
        Icons.rice_bowl_rounded,
        Icons.bakery_dining_rounded,
        Icons.apple_rounded,
      ];
    }
    if (theme.accentIcon == Icons.devices_rounded) {
      return const [
        Icons.devices_rounded,
        Icons.smartphone_rounded,
        Icons.laptop_mac_rounded,
        Icons.headphones_rounded,
        Icons.watch_rounded,
        Icons.camera_alt_rounded,
        Icons.memory_rounded,
      ];
    }
    if (theme.accentIcon == Icons.spa_rounded) {
      return const [
        Icons.spa_rounded,
        Icons.face_retouching_natural_rounded,
        Icons.health_and_safety_rounded,
        Icons.favorite_rounded,
        Icons.clean_hands_rounded,
        Icons.local_florist_rounded,
      ];
    }
    if (theme.accentIcon == Icons.card_giftcard_rounded) {
      return const [
        Icons.card_giftcard_rounded,
        Icons.redeem_rounded,
        Icons.celebration_rounded,
        Icons.cake_rounded,
        Icons.stars_rounded,
        Icons.auto_awesome_rounded,
      ];
    }

    return const [
      Icons.storefront_rounded,
      Icons.shopping_bag_rounded,
      Icons.local_offer_rounded,
      Icons.delivery_dining_rounded,
    ];
  }

  List<IconData> _repeatIcons(List<IconData> icons, int total) {
    if (icons.isEmpty)
      return List<IconData>.filled(total, Icons.circle_rounded);
    return List<IconData>.generate(
      total,
      (index) => icons[index % icons.length],
    );
  }

  Widget _buildPageBackground(_PageVisualTheme theme) {
    final patternIcons = _backgroundPatternIcons(theme);
    final repeatedIcons = _repeatIcons(patternIcons, 54);

    return IgnorePointer(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: theme.backgroundColors,
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
                child: Wrap(
                  spacing: 18,
                  runSpacing: 22,
                  children: repeatedIcons
                      .map(
                        (icon) => Icon(
                          icon,
                          size: 19,
                          color: black.withOpacity(0.08),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
            Positioned(
              top: -70,
              right: -35,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: white.withOpacity(0.20),
                ),
              ),
            ),
            Positioned(
              top: 180,
              left: -60,
              child: Container(
                width: 190,
                height: 190,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: white.withOpacity(0.14),
                ),
              ),
            ),
            Positioned(
              right: 20,
              top: 108,
              child: Opacity(
                opacity: 0.06,
                child: Icon(patternIcons.first, size: 120, color: black),
              ),
            ),
            Positioned(
              left: 20,
              bottom: 60,
              child: Opacity(
                opacity: 0.05,
                child: Icon(patternIcons.first, size: 140, color: black),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subArgs = _subcategoriesArgs();
    final ownersArgs = OwnersByTypeArgs(typeId: widget.businessTypeId);

    // Parallel: do not wait for subcategories before starting stores.
    final subcategoriesAsync = ref.watch(localizedSubcategoriesProvider(subArgs));
    final typeOwnersAsync = ref.watch(ownersByTypeProvider(ownersArgs));

    final subcategories = subcategoriesAsync.maybeWhen(
      data: (result) {
        if (result['success'] != true) return const <dynamic>[];
        return result['data'] as List<dynamic>? ?? const <dynamic>[];
      },
      orElse: () => const <dynamic>[],
    );
    final subcategoriesFailed = subcategoriesAsync.hasError ||
        subcategoriesAsync.maybeWhen(
          data: (r) => r['success'] != true,
          orElse: () => false,
        );

    return Scaffold(
      backgroundColor: greyBg,
      appBar: _chromeCollapsed
          ? null
          : AppChrome.bar(
              title: Text(_translateCategoryName(widget.categoryName)),
              centerTitle: false,
            ),
      body: subcategoriesFailed && subcategories.isEmpty
          ? _buildModernEmptyState()
          : _buildShopsBrowseBody(
              subcategories,
              typeOwnersAsync: typeOwnersAsync,
              subcategoriesLoading: subcategoriesAsync.isLoading,
            ),
    );
  }

  Widget _buildShopsBrowseBody(
    List<dynamic> subcategories, {
    required AsyncValue<OwnersBySubcategoryState> typeOwnersAsync,
    bool subcategoriesLoading = false,
  }) {
    // Always load type-level shops so we can hide "Offers" when none have promos
    // (API/cache may still return the Offers chip).
    final hasOfferStores = typeOwnersAsync.maybeWhen(
      data: (state) => state.items.any(_ownerHasActiveOffers),
      orElse: () => false,
    );
    final visibleSubcategories =
        _subcategoriesWithoutEmptyOffers(subcategories, hasOfferStores);

    final selectedOffersHidden = _selectedSubcategoryId != null &&
        !_visibleSubcategoryIds(visibleSubcategories)
            .contains(_selectedSubcategoryId);
    if (selectedOffersHidden) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_selectedSubcategoryId == null) return;
        if (_visibleSubcategoryIds(visibleSubcategories)
            .contains(_selectedSubcategoryId)) {
          return;
        }
        setState(() => _selectedSubcategoryId = null);
      });
    }

    final selectedId =
        selectedOffersHidden ? null : _selectedSubcategoryId;

    final AsyncValue<OwnersBySubcategoryState> ownersAsync;
    OwnersBySubcategoryArgs? subArgs;
    if (selectedId == null) {
      ownersAsync = typeOwnersAsync;
    } else {
      subArgs = OwnersBySubcategoryArgs(
        typeId: widget.businessTypeId,
        subcategoryId: selectedId,
      );
      ownersAsync = ref.watch(ownersBySubcategoryProvider(subArgs));
    }

    return ownersAsync.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => Column(
        children: [
          _buildShopsHeader(
            visibleSubcategories,
            subcategoriesLoading: subcategoriesLoading,
          ),
          Expanded(child: _buildModernLoadingState()),
        ],
      ),
      error: (err, stack) => Column(
        children: [
          _buildShopsHeader(
            visibleSubcategories,
            subcategoriesLoading: subcategoriesLoading,
          ),
          Expanded(child: _buildModernEmptyState()),
        ],
      ),
      data: (ownersState) {
        final shops = _filterShopsBySearch(
          ownersState.items
              .map((e) {
                final map = Map<String, dynamic>.from(e);
                map['business_type'] ??= widget.categoryName;
                return Shop.fromJson(map);
              })
              .where((shop) => shop.id != 0)
              .toList(),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildShopsHeader(
              visibleSubcategories,
              subcategoriesLoading: subcategoriesLoading,
            ),
            Expanded(
              child: shops.isEmpty
                  ? _buildModernEmptyState()
                  : _buildModernBusinessesList(
                      context,
                      shops,
                      isLoadingMore: ownersState.isLoadingMore,
                      ownersArgs: subArgs,
                      directTypeId:
                          selectedId == null ? widget.businessTypeId : null,
                    ),
            ),
          ],
        );
      },
    );
  }

  bool _ownerHasActiveOffers(Map<String, dynamic> owner) {
    final raw = owner['has_active_offers'];
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    final s = raw?.toString().toLowerCase().trim();
    return s == '1' || s == 'true' || s == 'yes';
  }

  Set<int> _visibleSubcategoryIds(List<dynamic> subcategories) {
    final ids = <int>{};
    for (final raw in subcategories) {
      if (raw is! Map) continue;
      final id = int.tryParse(raw['id']?.toString() ?? '');
      if (id != null) ids.add(id);
    }
    return ids;
  }

  List<dynamic> _subcategoriesWithoutEmptyOffers(
    List<dynamic> subcategories,
    bool hasOfferStores,
  ) {
    if (hasOfferStores) return subcategories;
    return subcategories.where((raw) {
      if (raw is! Map) return true;
      final name = (raw['name']?.toString() ?? '').trim();
      return !_isOffersSubcategoryName(name);
    }).toList();
  }

  bool _isOffersSubcategoryName(String name) {
    final n = name.toLowerCase().trim();
    if (n.isEmpty) return false;
    if (n == 'offers' ||
        n == 'offres' ||
        n == 'العروض' ||
        n == 'عروض' ||
        n == 'promo' ||
        n == 'promos' ||
        n == 'special promo') {
      return true;
    }
    return n.contains('offer') ||
        n.contains('offre') ||
        n.contains('عروض') ||
        n.contains('promo');
  }

  Widget _buildShopsHeader(
    List<dynamic> subcategories, {
    bool subcategoriesLoading = false,
  }) {
    final typeTitle = _translateCategoryName(widget.categoryName);
    final searchField = TextField(
      controller: _searchController,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: _tr(
          'category_details_page.search_in_shops',
          'Search in {type}',
        ).replaceAll('{type}', typeTitle),
        prefixIcon: const Icon(Icons.search_rounded),
        filled: true,
        fillColor: white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.grey.shade300),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary),
        ),
      ),
    );

    Widget? chipsRow;
    if (!_chromeCollapsed) {
      if (subcategories.isNotEmpty) {
        chipsRow = _buildSubcategoryFilterRow(subcategories);
      } else if (subcategoriesLoading) {
        chipsRow = _buildSubcategoryChipsSkeleton();
      }
    }

    return ColoredBox(
      color: greyBg,
      child: SafeArea(
        bottom: false,
        // Only pad for status bar when the app bar is hidden.
        top: _chromeCollapsed,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                _chromeCollapsed ? 4 : 16,
                _chromeCollapsed ? 8 : 12,
                16,
                8,
              ),
              child: Row(
                children: [
                  if (_chromeCollapsed) ...[
                    IconButton(
                      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Expanded(child: searchField),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: chipsRow ?? const SizedBox.shrink(),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _buildSubcategoryChipsSkeleton() {
    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        itemCount: 5,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, __) => Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: lightGrey.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              width: 44,
              height: 10,
              decoration: BoxDecoration(
                color: lightGrey.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubcategoryFilterRow(List<dynamic> subcategories) {
    final typeImage = _businessTypeImage();
    final cards = subcategories
        .whereType<Map>()
        .map((entry) {
          final id = int.tryParse(entry['id']?.toString() ?? '');
          if (id == null) return null;
          final subImage = (entry['image']?.toString() ?? '').trim();
          return {
            'id': id,
            'name': (entry['name']?.toString() ?? '').trim(),
            // Prefer subcategory image; otherwise use the parent type image.
            'image': subImage.isNotEmpty ? subImage : typeImage,
          };
        })
        .whereType<Map<String, dynamic>>()
        .toList();

    if (cards.isEmpty) return const SizedBox.shrink();

    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        itemCount: cards.length + 1,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          if (index == 0) {
            return _buildSubcategoryFilterItem(
              id: null,
              name: _tr('common.all', 'All'),
              image: typeImage,
              selected: _selectedSubcategoryId == null,
              theme: const _SubcategoryTheme(
                icon: Icons.apps_rounded,
                gradientColors: [Color(0xFF455A64), Color(0xFF78909C)],
                textColor: white,
              ),
            );
          }

          final card = cards[index - 1];
          final id = card['id'] as int;
          final name = (card['name'] as String).isEmpty
              ? _tr('common.all', 'All')
              : card['name'] as String;
          return _buildSubcategoryFilterItem(
            id: id,
            name: name,
            image: card['image'] as String?,
            selected: _selectedSubcategoryId == id,
            theme: _subcategoryTheme(name),
          );
        },
      ),
    );
  }

  /// Home-tile image for this business type (fallback when subcategory has none).
  String? _businessTypeImage() {
    final result = ref.watch(businessTypesProvider).asData?.value;
    if (result == null || result['success'] != true) return null;
    final list = result['data'];
    if (list is! List) return null;
    for (final raw in list) {
      if (raw is! Map) continue;
      final id = int.tryParse(raw['id']?.toString() ?? '');
      if (id != widget.businessTypeId) continue;
      final img = (raw['type_image']?.toString() ?? '').trim();
      return img.isEmpty ? null : img;
    }
    return null;
  }

  Widget _buildSubcategoryFilterItem({
    required int? id,
    required String name,
    required String? image,
    required bool selected,
    required _SubcategoryTheme theme,
  }) {
    return InkWell(
      onTap: () => _selectSubcategoryFilter(id),
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 76,
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppColors.primary : Colors.transparent,
                  width: 2.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ClipOval(
                child: image != null && image.isNotEmpty
                    ? CustomNetworkImage(
                        imageUrl: image,
                        fit: BoxFit.cover,
                        placeholder: 'default',
                        errorBuilder: (_, __, ___) {
                          final typeImg = _businessTypeImage();
                          if (typeImg != null &&
                              typeImg.isNotEmpty &&
                              typeImg != image) {
                            return CustomNetworkImage(
                              imageUrl: typeImg,
                              fit: BoxFit.cover,
                              placeholder: 'default',
                              errorBuilder: (_, __, ___) =>
                                  _subcategoryFilterFallback(theme),
                            );
                          }
                          return _subcategoryFilterFallback(theme);
                        },
                      )
                    : _subcategoryFilterFallback(theme),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? AppColors.primary : black,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _subcategoryFilterFallback(_SubcategoryTheme theme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: theme.gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(child: Icon(theme.icon, size: 28, color: theme.textColor)),
    );
  }

  // Returns a themed icon + gradient pair based on subcategory name keywords
  _SubcategoryTheme _subcategoryTheme(String name) {
    final n = name.toLowerCase();
    if (n.contains('vape') ||
        n.contains('tobacco') ||
        n.contains('cigarette') ||
        n.contains('ÙÙŠØ¨') ||
        n.contains('ØªØ¨Øº') ||
        n.contains('Ø³Ø¬Ø§Ø¦Ø±')) {
      return _SubcategoryTheme(
        icon: Icons.smoking_rooms_rounded,
        gradientColors: [const Color(0xFF3E2723), const Color(0xFF6D4C41)],
        textColor: white,
      );
    } else if (n.contains('kitchen') ||
        n.contains('cooking') ||
        n.contains('spice') ||
        n.contains('oil') ||
        n.contains('flour') ||
        n.contains('grain') ||
        n.contains('Ù…Ø·Ø¨Ø®') ||
        n.contains('Ø·Ø¨Ø®') ||
        n.contains('ØªÙˆØ§Ø¨Ù„') ||
        n.contains('Ø²ÙŠØª') ||
        n.contains('Ø¯Ù‚ÙŠÙ‚')) {
      return _SubcategoryTheme(
        icon: Icons.soup_kitchen_rounded,
        gradientColors: [const Color(0xFF1B5E20), const Color(0xFF43A047)],
        textColor: white,
      );
    } else if (n.contains('cafe') || n.contains('coffee') || n.contains('Ù‚Ù‡ÙˆØ©')) {
      return _SubcategoryTheme(
        icon: Icons.local_cafe_rounded,
        gradientColors: [const Color(0xFF6B3F2A), const Color(0xFFA0522D)],
        textColor: white,
      );
    } else if (n.contains('street') ||
        n.contains('fast') ||
        n.contains('burger') ||
        n.contains('Ø´Ø§Ø±Ø¹')) {
      return _SubcategoryTheme(
        icon: Icons.fastfood_rounded,
        gradientColors: [const Color(0xFFB85C00), const Color(0xFFE07B39)],
        textColor: white,
      );
    } else if (n.contains('snack') ||
        n.contains('sweet') ||
        n.contains('dessert') ||
        n.contains('Ø­Ù„Ùˆ')) {
      return _SubcategoryTheme(
        icon: Icons.bakery_dining_rounded,
        gradientColors: [const Color(0xFF5D2E8C), const Color(0xFF9B5DCC)],
        textColor: white,
      );
    } else if (n.contains('pizza') ||
        n.contains('pasta') ||
        n.contains('italian')) {
      return _SubcategoryTheme(
        icon: Icons.local_pizza_rounded,
        gradientColors: [const Color(0xFFC0392B), const Color(0xFFE74C3C)],
        textColor: white,
      );
    } else if (n.contains('sushi') ||
        n.contains('asian') ||
        n.contains('japanese')) {
      return _SubcategoryTheme(
        icon: Icons.ramen_dining_rounded,
        gradientColors: [const Color(0xFF1A535C), const Color(0xFF4ECDC4)],
        textColor: white,
      );
    } else if (n.contains('grill') ||
        n.contains('bbq') ||
        n.contains('meat') ||
        n.contains('Ù„Ø­Ù…')) {
      return _SubcategoryTheme(
        icon: Icons.outdoor_grill_rounded,
        gradientColors: [const Color(0xFF7D2B2B), const Color(0xFFC0392B)],
        textColor: white,
      );
    } else if (n.contains('restaurant') || n.contains('Ù…Ø·Ø¹Ù…')) {
      return _SubcategoryTheme(
        icon: Icons.restaurant_rounded,
        gradientColors: [const Color(0xFF2C3E50), const Color(0xFF4A6741)],
        textColor: white,
      );
    } else {
      return _SubcategoryTheme(
        icon: Icons.storefront_rounded,
        gradientColors: [const Color(0xFF34495E), const Color(0xFF5D6D7E)],
        textColor: white,
      );
    }
  }

  Widget _buildModernBusinessesList(
    BuildContext context,
    List<Shop> shops, {
    required bool isLoadingMore,
    OwnersBySubcategoryArgs? ownersArgs,
    int? directTypeId,
  }) {
    final itemCount = shops.length + (isLoadingMore ? 1 : 0);

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          decoration: BoxDecoration(
            color: greyBg,
            boxShadow: [
              BoxShadow(
                color: lightGrey,
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            backgroundColor: primaryYellow,
            color: white,
            onRefresh: () async {
              ref.invalidate(
                localizedSubcategoriesProvider(_subcategoriesArgs()),
              );
              if (directTypeId != null) {
                await ref
                    .read(
                      ownersByTypeProvider(
                        OwnersByTypeArgs(typeId: directTypeId),
                      ).notifier,
                    )
                    .refresh();
              } else if (ownersArgs != null) {
                await ref
                    .read(ownersBySubcategoryProvider(ownersArgs).notifier)
                    .refresh();
              }
            },
            child: ListView.builder(
              controller: _shopsScrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: itemCount,
              itemBuilder: (context, index) {
                if (index >= shops.length) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }

                final shop = shops[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: ShopCard(
                    shop: shop,
                    onTap: () => _navigateToShopPage(context, shop),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModernLoadingState() {
    return Column(
      children: [
        // Header skeleton
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: greyBg,
            boxShadow: [
              BoxShadow(
                color: lightGrey,
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 120,
                height: 32,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              const Spacer(),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: lightGrey,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),

        // Businesses list skeleton
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: 6,
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Container(
                  height: 120,
                  decoration: BoxDecoration(
                    color: white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: lightGrey,
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Image skeleton
                      Container(
                        width: 100,
                        height: 100,
                        margin: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: lightGrey,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Title skeleton
                              Container(
                                width: 150,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 8),
                              // Rating skeleton
                              Container(
                                width: 80,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 8),
                              // Description skeleton
                              Container(
                                width: double.infinity,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 200,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const Spacer(),
                              // Status skeleton
                              Container(
                                width: 60,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildModernErrorState(String error) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 64),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    color: secondaryRed.withOpacity(0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.error_outline_rounded,
                    size: 40,
                    color: secondaryRed,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  _tr(
                    "category_details_page.Something_went_wrong",
                    "Something went wrong",
                  ),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: black,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  error,
                  style: TextStyle(fontSize: 14, color: greyText, height: 1.4),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    ref.invalidate(
                      localizedSubcategoriesProvider(_subcategoriesArgs()),
                    );
                    if (_selectedSubcategoryId != null) {
                      ref
                          .read(
                            ownersBySubcategoryProvider(
                              OwnersBySubcategoryArgs(
                                typeId: widget.businessTypeId,
                                subcategoryId: _selectedSubcategoryId!,
                              ),
                            ).notifier,
                          )
                          .refresh();
                    } else {
                      ref
                          .read(
                            ownersByTypeProvider(
                              OwnersByTypeArgs(typeId: widget.businessTypeId),
                            ).notifier,
                          )
                          .refresh();
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: secondaryRed,
                    foregroundColor: white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 14,
                    ),
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  child: Text(
                    _tr("category_details_page.Try_Again", "Try Again"),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildModernEmptyState() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 64),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.search_off_rounded,
                    size: 50,
                    color: greyText,
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  _tr(
                    "category_details_page.no_category_found",
                    "No {category} found",
                  ).replaceAll(
                    '{category}',
                    _translateCategoryName(widget.categoryName),
                  ),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: black,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  _tr(
                    "category_details_page.We_couldn't_find_any_businesses_in_this_category",
                    "We couldn't find any businesses in this category.",
                  ),
                  style: TextStyle(fontSize: 15, color: greyText, height: 1.4),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _tr(
                    "category_details_page.Please_check_back_later",
                    "Please check back later.",
                  ),
                  style: TextStyle(fontSize: 14, color: greyText),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: secondaryRed,
                    foregroundColor: white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 14,
                    ),
                    minimumSize: const Size(double.infinity, 50),
                  ),
                  child: Text(
                    _tr("category_details_page.Go_Back", "Go Back"),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SubcategoryTheme {
  final IconData icon;
  final List<Color> gradientColors;
  final Color textColor;

  const _SubcategoryTheme({
    required this.icon,
    required this.gradientColors,
    required this.textColor,
  });
}

class _PageVisualTheme {
  final List<Color> backgroundColors;
  final List<Color> appBarColors;
  final IconData accentIcon;

  const _PageVisualTheme({
    required this.backgroundColors,
    required this.appBarColors,
    required this.accentIcon,
  });
}
