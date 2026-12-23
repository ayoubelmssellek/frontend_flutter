import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/providers/uniqque_market_providers.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_text_styles.dart';
import 'package:food_app/widgets/bussness_profile/cart_bottom_bar.dart';
import 'package:food_app/widgets/bussness_profile/product_card.dart';

String _depTr(String key, String fallback) {
  try {
    final full = 'market_catalog.$key';
    final t = full.tr();
    return t == full ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

String hubKeyOfProduct(Map<String, dynamic> p) {
  final parent = (p['parent_category_name']?.toString() ?? '').trim();
  if (parent.isNotEmpty) return parent;
  return (p['category_name']?.toString() ?? '').trim();
}

String leafKeyOfProduct(Map<String, dynamic> p) {
  return (p['category_name']?.toString() ?? '').trim();
}

/// Department browse: tap a chip to filter; on All, scroll highlights chips in red.
/// Uses the same [ProductCard] / [ProductModal] as normal store profiles.
class UniqqueMarketDepartmentPage extends ConsumerStatefulWidget {
  const UniqqueMarketDepartmentPage({
    super.key,
    required this.shop,
    required this.departmentName,
    this.products = const [],
    this.categoryImage,
  });

  final Shop shop;
  final String departmentName;
  /// When empty, products are loaded for [departmentName] on open.
  final List<Map<String, dynamic>> products;
  /// Image of the tile the client tapped. The first circle uses this.
  final String? categoryImage;

  @override
  ConsumerState<UniqqueMarketDepartmentPage> createState() =>
      _UniqqueMarketDepartmentPageState();
}

class _UniqqueMarketDepartmentPageState
    extends ConsumerState<UniqqueMarketDepartmentPage> {
  static const String _allKey = '__all__';

  /// Click filter: All = every leaf; otherwise one child only.
  String _filterCategory = _allKey;
  /// Scroll highlight while All is selected (does not filter).
  String _scrollHighlight = _allKey;
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  final ScrollController _scrollController = ScrollController();
  final ScrollController _chipsController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {};
  final Map<String, GlobalKey> _chipKeys = {};

  bool _isProgrammaticScroll = false;
  bool _categorySyncScheduled = false;
  List<String> _leafCategories = const [];

  String get _chipSelected =>
      _filterCategory == _allKey ? _scrollHighlight : _filterCategory;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim();
      if (q == _query) return;
      setState(() => _query = q);
    });
    _scrollController.addListener(_scheduleSelectedCategorySync);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_scheduleSelectedCategorySync);
    _scrollController.dispose();
    _chipsController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _resolvedProducts(
    List<Map<String, dynamic>> fetched,
  ) {
    if (widget.products.isNotEmpty) {
      final target = widget.departmentName.trim().toLowerCase();
      return widget.products
          .where((p) => hubKeyOfProduct(p).toLowerCase() == target)
          .toList();
    }
    return fetched;
  }

  List<String> _leafCategoriesFor(List<Map<String, dynamic>> departmentProducts) {
    final order = <String>[];
    final seen = <String>{};
    for (final p in departmentProducts) {
      final leaf = leafKeyOfProduct(p);
      if (leaf.isEmpty) continue;
      if (seen.add(leaf)) order.add(leaf);
    }
    return order;
  }

  List<String> _circleKeysFor(List<String> leaves) {
    if (leaves.isEmpty) return const [_allKey];
    if (leaves.length == 1 && leaves.first == widget.departmentName) {
      return const [_allKey];
    }
    return [_allKey, ...leaves];
  }

  Map<String, List<Map<String, dynamic>>> _groupedByLeafFor(
    List<Map<String, dynamic>> departmentProducts,
    List<String> leaves,
  ) {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final leaf in leaves) {
      map[leaf] = [];
    }
    for (final p in departmentProducts) {
      final leaf = leafKeyOfProduct(p);
      if (leaf.isEmpty) continue;
      map.putIfAbsent(leaf, () => []).add(p);
    }
    return map;
  }

  Map<String, List<Map<String, dynamic>>> _filteredGrouped(
    Map<String, List<Map<String, dynamic>>> grouped,
  ) {
    if (_filterCategory == _allKey) return grouped;
    final items = grouped[_filterCategory];
    if (items == null || items.isEmpty) return const {};
    return {_filterCategory: items};
  }

  /// Image of the category tile the client opened. The first circle uses this,
  /// not the first product photo.
  String? _clickedCategoryImage() {
    final passed = (widget.categoryImage ?? '').trim();
    if (passed.isNotEmpty) return passed;
    final hubs = ref
        .watch(marketCatalogHubProvider(widget.shop.id.toString()))
        .asData
        ?.value;
    if (hubs == null) return null;
    final target = widget.departmentName.trim().toLowerCase();
    for (final hub in hubs) {
      final name = (hub['name']?.toString() ?? '').trim().toLowerCase();
      if (name != target) continue;
      final image = (hub['image']?.toString() ?? '').trim();
      if (image.isNotEmpty) return image;
    }
    return null;
  }

  String? _imageForCategory(
    String key,
    List<Map<String, dynamic>> departmentProducts, {
    String? clickedCategoryImage,
  }) {
    if (key == _allKey &&
        clickedCategoryImage != null &&
        clickedCategoryImage.isNotEmpty) {
      return clickedCategoryImage;
    }
    final list = key == _allKey
        ? departmentProducts
        : departmentProducts.where((p) => leafKeyOfProduct(p) == key);
    if (key != _allKey) {
      for (final p in list) {
        final url = p['category_image']?.toString().trim() ?? '';
        if (url.isNotEmpty) return url;
      }
    }
    for (final p in list) {
      final url =
          (p['product_image'] ?? p['image'])?.toString().trim() ?? '';
      if (url.isNotEmpty) return url;
    }
    return null;
  }

  List<Map<String, dynamic>> _searchResultsFor(
    List<Map<String, dynamic>> departmentProducts,
  ) {
    if (_query.isEmpty) return const [];
    final q = _query.toLowerCase();
    final scoped = _filterCategory == _allKey
        ? departmentProducts
        : departmentProducts
            .where((p) => leafKeyOfProduct(p) == _filterCategory)
            .toList();
    return scoped.where((p) {
      final name =
          (p['product_name'] ?? p['name'])?.toString().toLowerCase() ?? '';
      final cat = leafKeyOfProduct(p).toLowerCase();
      final desc = (p['description'] ?? p['product_description'])
              ?.toString()
              .toLowerCase() ??
          '';
      return name.contains(q) || cat.contains(q) || desc.contains(q);
    }).toList();
  }

  String _labelFor(String key) {
    if (key == _allKey) return _depTr('all', 'All');
    return key;
  }

  void _scheduleSelectedCategorySync() {
    // Scroll-spy only when showing the full list (All).
    if (_filterCategory != _allKey) return;
    if (_categorySyncScheduled || _isProgrammaticScroll) return;
    if (_searchOpen && _query.isNotEmpty) return;
    _categorySyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _categorySyncScheduled = false;
      _syncSelectedCategoryWithScroll();
    });
  }

  void _syncSelectedCategoryWithScroll() {
    if (!mounted || _isProgrammaticScroll) return;
    if (_filterCategory != _allKey) return;
    if (!_scrollController.hasClients) return;

    final media = MediaQuery.of(context);
    final probeY = media.padding.top + kToolbarHeight + 120;

    final ordered = _leafCategories;
    String? activeCategory;
    double bestTop = double.negativeInfinity;

    for (final category in ordered) {
      final key = _sectionKeys[category];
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

    if (_scrollController.offset < 40) {
      activeCategory = _allKey;
    }

    if (activeCategory == null || activeCategory == _scrollHighlight) return;

    final selected = activeCategory;
    setState(() => _scrollHighlight = selected);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollActiveChipIntoView(selected);
    });
  }

  void _scrollActiveChipIntoView(String category) {
    final key = _chipKeys[category];
    final ctx = key?.currentContext;
    if (ctx != null && ctx.mounted) {
      try {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 240),
          alignment: 0.5,
          curve: Curves.easeOut,
        );
      } catch (_) {}
    }
  }

  void _onCategoryTapped(String key) {
    setState(() {
      _filterCategory = key;
      _scrollHighlight = key;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollActiveChipIntoView(key);
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final hubArgs = MarketHubProductsArgs(
      shopId: widget.shop.id.toString(),
      hubName: widget.departmentName,
    );
    final productsAsync = widget.products.isNotEmpty
        ? AsyncValue.data(widget.products)
        : ref.watch(marketHubProductsProvider(hubArgs));

    return productsAsync.when(
      loading: () => Scaffold(
        backgroundColor: AppColors.pageBg,
        appBar: AppChrome.bar(title: Text(widget.departmentName)),
        body: const Center(child: CircularProgressIndicator()),
        bottomNavigationBar: CartBottomBar(shop: widget.shop.toJson()),
      ),
      error: (_, __) => Scaffold(
        backgroundColor: AppColors.pageBg,
        appBar: AppChrome.bar(title: Text(widget.departmentName)),
        body: Center(
          child: Text(
            _depTr('no_products', 'No products found'),
            style: AppTextStyles.cairo(color: AppColors.muted),
          ),
        ),
        bottomNavigationBar: CartBottomBar(shop: widget.shop.toJson()),
      ),
      data: (fetched) => _buildLoadedBody(_resolvedProducts(fetched)),
    );
  }

  Widget _buildLoadedBody(List<Map<String, dynamic>> departmentProducts) {
    final searching = _searchOpen && _query.isNotEmpty;
    final leaves = _leafCategoriesFor(departmentProducts);
    _leafCategories = leaves;
    final fullGrouped = _groupedByLeafFor(departmentProducts, leaves);
    final grouped = _filteredGrouped(fullGrouped);
    final keep = fullGrouped.keys.toSet();
    _sectionKeys.removeWhere((k, _) => !keep.contains(k));
    final circleKeys = _circleKeysFor(leaves);
    final clickedCategoryImage = _clickedCategoryImage();

    return Scaffold(
      backgroundColor: AppColors.pageBg,
      appBar: AppChrome.bar(
        title: Text(widget.departmentName),
        actions: [
          IconButton(
            tooltip: _depTr('search_in_category', 'Search in category'),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) {
                  _searchCtrl.clear();
                  _query = '';
                }
              });
            },
            icon: Icon(
              _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          ColoredBox(
            color: AppColors.canvas,
            child: Column(
              children: [
                if (_searchOpen)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      style: AppTextStyles.cairo(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                      decoration: InputDecoration(
                        hintText: _depTr(
                          'search_in_category',
                          'Search in {cat}',
                        ).replaceAll('{cat}', widget.departmentName),
                        hintStyle: AppTextStyles.cairo(
                          color: AppColors.mutedSoft,
                          fontSize: 14,
                        ),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: AppColors.muted,
                        ),
                        filled: true,
                        fillColor: AppColors.surfaceSoft,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                if (!searching)
                  _CircleCategoryRow(
                    keys: circleKeys,
                    selected: _chipSelected,
                    labelFor: _labelFor,
                    imageFor: (key) => _imageForCategory(
                      key,
                      departmentProducts,
                      clickedCategoryImage: clickedCategoryImage,
                    ),
                    chipKeys: _chipKeys,
                    controller: _chipsController,
                    onSelected: _onCategoryTapped,
                  ),
              ],
            ),
          ),
          Expanded(
            child: searching
                ? _buildSearchList(_searchResultsFor(departmentProducts))
                : _buildSectionedList(grouped),
          ),
        ],
      ),
      bottomNavigationBar: CartBottomBar(shop: widget.shop.toJson()),
    );
  }

  Widget _buildSearchList(List<Map<String, dynamic>> results) {
    if (results.isEmpty) {
      return Center(
        child: Text(
          _depTr('no_products', 'No products found'),
          style: AppTextStyles.cairo(color: AppColors.muted),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: results.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: ProductCard(
            product: results[index],
            shop: widget.shop,
          ),
        );
      },
    );
  }

  Widget _buildSectionedList(
    Map<String, List<Map<String, dynamic>>> grouped,
  ) {
    if (grouped.isEmpty) {
      return Center(
        child: Text(
          _depTr('no_products', 'No products in this category'),
          style: AppTextStyles.cairo(color: AppColors.muted),
        ),
      );
    }

    final entries = grouped.entries.toList();
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        final sectionKey =
            _sectionKeys.putIfAbsent(entry.key, GlobalKey.new);
        final selected = _chipSelected == entry.key ||
            (_chipSelected == _allKey && index == 0);

        return KeyedSubtree(
          key: sectionKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 20,
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primary
                            : AppColors.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        entry.key,
                        style: AppTextStyles.cairo(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: selected ? AppColors.primary : AppColors.ink,
                        ),
                      ),
                    ),
                    Text(
                      '${entry.value.length} ${_depTr('items', 'items')}',
                      style: AppTextStyles.cairo(
                        fontSize: 14,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              ...entry.value.map(
                (p) => Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: ProductCard(
                    product: p,
                    shop: widget.shop,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}

class _CircleCategoryRow extends StatelessWidget {
  const _CircleCategoryRow({
    required this.keys,
    required this.selected,
    required this.labelFor,
    required this.imageFor,
    required this.onSelected,
    required this.chipKeys,
    this.controller,
  });

  final List<String> keys;
  final String selected;
  final String Function(String) labelFor;
  final String? Function(String) imageFor;
  final ValueChanged<String> onSelected;
  final Map<String, GlobalKey> chipKeys;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 108,
      child: ListView.separated(
        controller: controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
        itemCount: keys.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final key = keys[index];
          final sel = key == selected;
          final label = labelFor(key);
          final image = imageFor(key);
          final chipKey = chipKeys.putIfAbsent(key, GlobalKey.new);

          return KeyedSubtree(
            key: chipKey,
            child: InkWell(
              onTap: () => onSelected(key),
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 72,
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 64,
                      height: 64,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: sel ? AppColors.primary : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                      child: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.surfaceStrong,
                          border: Border.all(color: AppColors.hairlineSoft),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: image != null && image.isNotEmpty
                            ? CustomNetworkImage(
                                imageUrl: image,
                                fit: BoxFit.cover,
                                placeholder: 'restaurant',
                              )
                            : Icon(
                                key == '__all__'
                                    ? Icons.apps_rounded
                                    : Icons.category_outlined,
                                color: sel ? AppColors.primary : AppColors.muted,
                                size: 28,
                              ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.cairo(
                        fontSize: 12,
                        fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                        color: sel ? AppColors.primary : AppColors.body,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Global product search across the whole Uniqque Market catalog.
class UniqqueMarketGlobalSearchPage extends ConsumerStatefulWidget {
  const UniqqueMarketGlobalSearchPage({
    super.key,
    required this.shop,
    required this.products,
  });

  final Shop shop;
  final List<Map<String, dynamic>> products;

  @override
  ConsumerState<UniqqueMarketGlobalSearchPage> createState() =>
      _UniqqueMarketGlobalSearchPageState();
}

class _UniqqueMarketGlobalSearchPageState
    extends ConsumerState<UniqqueMarketGlobalSearchPage> {
  final TextEditingController _ctrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() {
      final q = _ctrl.text.trim();
      if (q == _query) return;
      setState(() => _query = q);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _results {
    if (_query.isEmpty) return const [];
    final q = _query.toLowerCase();
    return widget.products.where((p) {
      final name =
          (p['product_name'] ?? p['name'])?.toString().toLowerCase() ?? '';
      final cat = leafKeyOfProduct(p).toLowerCase();
      final parent = (p['parent_category_name']?.toString() ?? '').toLowerCase();
      final desc = (p['description'] ?? p['product_description'])
              ?.toString()
              .toLowerCase() ??
          '';
      return name.contains(q) ||
          cat.contains(q) ||
          parent.contains(q) ||
          desc.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final results = _results;

    return Scaffold(
      backgroundColor: AppColors.pageBg,
      appBar: AppChrome.bar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          decoration: InputDecoration(
            hintText: _depTr('search_all_products', 'Search all products'),
            border: InputBorder.none,
            hintStyle: AppTextStyles.cairo(
              color: AppColors.muted,
              fontSize: 16,
            ),
          ),
          style: AppTextStyles.cairo(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.ink,
          ),
        ),
        actions: [
          if (_query.isNotEmpty)
            IconButton(
              onPressed: () {
                _ctrl.clear();
                setState(() => _query = '');
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: _query.isEmpty
          ? Center(
              child: Text(
                _depTr(
                  'search_all_hint',
                  'Search products across Uniqque Market',
                ),
                style: AppTextStyles.cairo(color: AppColors.muted),
              ),
            )
          : results.isEmpty
              ? Center(
                  child: Text(
                    _depTr('no_products', 'No products found'),
                    style: AppTextStyles.cairo(color: AppColors.muted),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ProductCard(
                        product: results[index],
                        shop: widget.shop,
                      ),
                    );
                  },
                ),
      bottomNavigationBar: CartBottomBar(shop: widget.shop.toJson()),
    );
  }
}
