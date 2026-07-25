import 'dart:async';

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

  @override
  void initState() {
    super.initState();
    if (widget.initialSubcategoryId != null &&
        widget.initialSubcategoryId! > 0) {
      _selectedSubcategoryId = widget.initialSubcategoryId;
    }
    _shopsScrollController.addListener(_onShopsScroll);
  }

  @override
  void dispose() {
    _shopsScrollController.removeListener(_onShopsScroll);
    _shopsScrollController.dispose();
    super.dispose();
  }

  void _onShopsScroll() {
    if (!_shopsScrollController.hasClients) return;
    final selectedId = _selectedSubcategoryId;
    if (selectedId == null) return;

    final pos = _shopsScrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200) {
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
  }

  String _subcategoryNameById(List<dynamic> subcategories, int id) {
    for (final entry in subcategories) {
      if (entry is! Map) continue;
      final entryId = int.tryParse(entry['id']?.toString() ?? '');
      if (entryId == id) {
        return entry['name']?.toString() ?? '';
      }
    }
    return '';
  }

  SubcategoriesByTypeArgs _subcategoriesArgs() {
    return SubcategoriesByTypeArgs(
      typeId: widget.businessTypeId,
      languageCode: context.locale.languageCode,
    );
  }

  void _navigateToShopPage(BuildContext context, Shop shop) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RestaurantProfile(shop: shop, business: null),
      ),
    );
  }

  // ✅ ADDED: Translate category name
  String _translateCategoryName(String categoryName) {
    final lowerName = categoryName.toLowerCase();

    // Your specific categories
    if (lowerName.contains('restaurant') ||
        lowerName.contains('food') ||
        lowerName.contains('meal')) {
      return _tr('categories.restaurants', 'مطاعم');
    } else if (lowerName.contains('shop') ||
        lowerName.contains('store') ||
        lowerName.contains('boutique')) {
      return _tr('categories.shop', 'متجر');
    } else if (lowerName.contains('electronic') ||
        lowerName.contains('electronics') ||
        lowerName.contains('tech')) {
      return _tr('categories.electronics', 'إلكترونيات');
    } else if (lowerName.contains('supermarket') ||
        lowerName.contains('grocery') ||
        lowerName.contains('groceries')) {
      return _tr('categories.supermarket', 'سوبرماركت');
    } else if (lowerName.contains('gift') || lowerName.contains('present')) {
      return _tr('categories.gifts', 'هدايا');
    } else if (lowerName.contains('para') ||
        lowerName.contains('parapharmacy') ||
        lowerName.contains('beauty') ||
        lowerName.contains('beuty') ||
        lowerName.contains('cosmetic')) {
      return _tr('categories.parapharmacy_beauty', ' صحة وجمال  ');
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
    final subcategoriesAsync = ref.watch(
      localizedSubcategoriesProvider(_subcategoriesArgs()),
    );

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppChrome.bar(
        title: Text(_translateCategoryName(widget.categoryName)),
        centerTitle: false,
      ),
      body: subcategoriesAsync.when(
        loading: () => _buildModernLoadingState(),
        error: (err, stack) => _buildModernErrorState(
          _tr(
            "category_details_page.Failed_to_load_businesses : $err",
            "Failed to load businesses : $err",
          ),
        ),
        data: (subcategoriesResult) {
          if ((subcategoriesResult['cache_stale'] ?? false) == true) {
            unawaited(
              refreshSubcategoriesInBackground(
                ref,
                typeId: widget.businessTypeId,
                languageCode: context.locale.languageCode,
              ),
            );
          }

          if (subcategoriesResult['success'] != true) {
            return _buildModernErrorState(
              _tr(
                "category_details_page.Failed_to_load_businesses",
                "Failed to load businesses",
              ),
            );
          }

          final subcategories =
              subcategoriesResult['data'] as List<dynamic>? ?? [];
          if (subcategories.isEmpty) {
            return _buildModernEmptyState();
          }

          final selectedId = _selectedSubcategoryId;
          if (selectedId == null) {
            return _buildSubcategorySelection(subcategories);
          }

          final ownersArgs = OwnersBySubcategoryArgs(
            typeId: widget.businessTypeId,
            subcategoryId: selectedId,
          );
          final ownersAsync = ref.watch(ownersBySubcategoryProvider(ownersArgs));

          return ownersAsync.when(
            loading: () => _buildModernLoadingState(),
            error: (err, stack) => _buildModernErrorState(
              _tr(
                "category_details_page.Failed_to_load_businesses : $err",
                "Failed to load businesses : $err",
              ),
            ),
            data: (ownersState) {
              final shops = ownersState.items
                  .map(Shop.fromJson)
                  .where((shop) => shop.id != 0)
                  .toList();

              return Column(
                children: [
                  _buildSubcategoriesSection(
                    subcategories,
                    selectedName: _subcategoryNameById(
                      subcategories,
                      selectedId,
                    ),
                  ),
                  Expanded(
                    child: shops.isEmpty
                        ? _buildModernEmptyState()
                        : _buildModernBusinessesList(
                            context,
                            shops,
                            isLoadingMore: ownersState.isLoadingMore,
                            ownersArgs: ownersArgs,
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  // Returns a themed icon + gradient pair based on subcategory name keywords
  _SubcategoryTheme _subcategoryTheme(String name) {
    final n = name.toLowerCase();
    if (n.contains('cafe') || n.contains('coffee') || n.contains('قهوة')) {
      return _SubcategoryTheme(
        icon: Icons.local_cafe_rounded,
        gradientColors: [const Color(0xFF6B3F2A), const Color(0xFFA0522D)],
        textColor: white,
      );
    } else if (n.contains('street') ||
        n.contains('fast') ||
        n.contains('burger') ||
        n.contains('شارع')) {
      return _SubcategoryTheme(
        icon: Icons.fastfood_rounded,
        gradientColors: [const Color(0xFFB85C00), const Color(0xFFE07B39)],
        textColor: white,
      );
    } else if (n.contains('snack') ||
        n.contains('sweet') ||
        n.contains('dessert') ||
        n.contains('حلو')) {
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
        n.contains('لحم')) {
      return _SubcategoryTheme(
        icon: Icons.outdoor_grill_rounded,
        gradientColors: [const Color(0xFF7D2B2B), const Color(0xFFC0392B)],
        textColor: white,
      );
    } else if (n.contains('restaurant') || n.contains('مطعم')) {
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

  Widget _buildSubcategorySelection(List<dynamic> subcategories) {
    final cards = subcategories
        .whereType<Map>()
        .map((entry) {
          final id = int.tryParse(entry['id']?.toString() ?? '');
          if (id == null) return null;
          return {
            'id': id,
            'name': (entry['name']?.toString() ?? '').trim(),
            'image': entry['image']?.toString(),
          };
        })
        .whereType<Map<String, dynamic>>()
        .toList();

    return Container(
      color: greyBg,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Text(
                _tr('category_details_page.choose_subcategory', 'اختر تصنيفًا'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: greyText,
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 0.88,
              ),
              delegate: SliverChildBuilderDelegate((context, index) {
                final card = cards[index];
                final id = card['id'] as int;
                final rawName = (card['name'] as String).isEmpty
                    ? _tr('common.all', 'الكل')
                    : card['name'] as String;
                final name = rawName;
                final image = card['image'] as String?;
                final theme = _subcategoryTheme(rawName);

                return GestureDetector(
                  onTap: () {
                    if (!mounted) return;
                    setState(() => _selectedSubcategoryId = id);
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        // Background: real image or themed gradient
                        image != null && image.isNotEmpty
                            ? CustomNetworkImage(
                                imageUrl: image,
                                fit: BoxFit.cover,
                                placeholder: 'default',
                                errorBuilder: (_, __, ___) =>
                                    _subcategoryFallback(theme),
                              )
                            : _subcategoryFallback(theme),

                        // Dark gradient overlay at bottom
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.transparent,
                                  Colors.black.withOpacity(0.18),
                                  Colors.black.withOpacity(0.68),
                                ],
                                stops: const [0.35, 0.6, 1.0],
                              ),
                            ),
                          ),
                        ),

                        // Name overlaid at bottom without covering the image artwork.
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 12,
                          child: Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: white,
                              height: 1.2,
                              shadows: [
                                Shadow(color: Colors.black54, blurRadius: 4),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }, childCount: cards.length),
            ),
          ),
        ],
      ),
    );
  }

  Widget _subcategoryFallback(_SubcategoryTheme theme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: theme.gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(child: Icon(theme.icon, size: 52, color: theme.textColor)),
    );
  }

  Widget _buildSubcategoriesSection(
    List<dynamic> subcategories, {
    String? selectedName,
  }) {
    return Container(
      width: double.infinity,
      color: greyBg,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8DA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFEFE2A0)),
              ),
              child: Text(
                selectedName?.isNotEmpty == true
                    ? selectedName!
                    : _tr('category_details_page.subcategory', 'Subcategory'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: black,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          TextButton.icon(
            onPressed: () {
              if (!mounted) return;
              setState(() {
                _selectedSubcategoryId = null;
              });
            },
            icon: const Icon(Icons.grid_view_rounded, size: 16),
            label: Text(
              _tr('category_details_page.change_subcategory', 'Change'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            style: TextButton.styleFrom(
              foregroundColor: secondaryRed,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              backgroundColor: secondaryRed.withOpacity(0.08),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernBusinessesList(
    BuildContext context,
    List<Shop> shops, {
    required bool isLoadingMore,
    required OwnersBySubcategoryArgs ownersArgs,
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
              await ref
                  .read(ownersBySubcategoryProvider(ownersArgs).notifier)
                  .refresh();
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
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
  }

  Widget _buildModernEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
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
              child: Icon(Icons.search_off_rounded, size: 50, color: greyText),
            ),
            const SizedBox(height: 24),
            // ✅ UPDATED: Use translated category name in empty state message
            Text(
              _tr(
                "category_details_page.no_category_found",
                "لم يتم العثور على {category}",
              ).replaceAll(
                '{category}',
                _translateCategoryName(widget.categoryName),
              ),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: black,
              ),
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
