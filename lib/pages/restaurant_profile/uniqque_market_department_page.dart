import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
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

/// Department browse: circular subcategory chips + sectioned product list.
/// Uses the same [ProductCard] / [ProductModal] as normal store profiles.
class UniqqueMarketDepartmentPage extends ConsumerStatefulWidget {
  const UniqqueMarketDepartmentPage({
    super.key,
    required this.shop,
    required this.departmentName,
    required this.products,
  });

  final Shop shop;
  final String departmentName;
  final List<Map<String, dynamic>> products;

  @override
  ConsumerState<UniqqueMarketDepartmentPage> createState() =>
      _UniqqueMarketDepartmentPageState();
}

class _UniqqueMarketDepartmentPageState
    extends ConsumerState<UniqqueMarketDepartmentPage> {
  static const String _allKey = '__all__';

  String _selectedCategory = _allKey;
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  final ScrollController _scrollController = ScrollController();
  final ScrollController _chipsController = ScrollController();
  final Map<String, GlobalKey> _sectionKeys = {};
  final Map<String, GlobalKey> _chipKeys = {};

  bool _isProgrammaticScroll = false;
  bool _categorySyncScheduled = false;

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

  List<Map<String, dynamic>> get _departmentProducts {
    return widget.products
        .where((p) => hubKeyOfProduct(p) == widget.departmentName)
        .toList();
  }

  List<String> get _leafCategories {
    final order = <String>[];
    final seen = <String>{};
    for (final p in _departmentProducts) {
      final leaf = leafKeyOfProduct(p);
      if (leaf.isEmpty) continue;
      if (seen.add(leaf)) order.add(leaf);
    }
    return order;
  }

  List<String> get _circleKeys {
    final leaves = _leafCategories;
    if (leaves.isEmpty) return const [_allKey];
    if (leaves.length == 1 && leaves.first == widget.departmentName) {
      return const [_allKey];
    }
    return [_allKey, ...leaves];
  }

  Map<String, List<Map<String, dynamic>>> get _groupedByLeaf {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final leaf in _leafCategories) {
      map[leaf] = [];
    }
    for (final p in _departmentProducts) {
      final leaf = leafKeyOfProduct(p);
      if (leaf.isEmpty) continue;
      map.putIfAbsent(leaf, () => []).add(p);
    }
    return map;
  }

  String? _imageForCategory(String key) {
    final list = key == _allKey
        ? _departmentProducts
        : _departmentProducts.where((p) => leafKeyOfProduct(p) == key);
    for (final p in list) {
      final url =
          (p['product_image'] ?? p['image'])?.toString().trim() ?? '';
      if (url.isNotEmpty) return url;
    }
    return null;
  }

  List<Map<String, dynamic>> get _searchResults {
    if (_query.isEmpty) return const [];
    final q = _query.toLowerCase();
    return _departmentProducts.where((p) {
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
    if (!_scrollController.hasClients) return;

    final media = MediaQuery.of(context);
    final probeY = media.padding.top + kToolbarHeight + 120;

    final ordered = _leafCategories;
    String? activeCategory = _allKey;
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

    if (_scrollController.offset < 48) {
      activeCategory = _allKey;
    }

    if (activeCategory == null || activeCategory == _selectedCategory) return;

    final selected = activeCategory;
    setState(() => _selectedCategory = selected);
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

  Future<void> _onCategoryTapped(String key) async {
    setState(() => _selectedCategory = key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollActiveChipIntoView(key);
    });

    if (!_scrollController.hasClients) return;
    _isProgrammaticScroll = true;
    try {
      if (key == _allKey) {
        await _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeInOut,
        );
      } else {
        final sectionKey = _sectionKeys[key];
        final ctx = sectionKey?.currentContext;
        if (ctx != null && ctx.mounted) {
          await Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 320),
            alignment: 0.02,
            curve: Curves.easeInOut,
          );
          await Future<void>.delayed(const Duration(milliseconds: 80));
        }
      }
    } catch (_) {
      // Section may have been disposed mid-scroll.
    } finally {
      if (mounted) _isProgrammaticScroll = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final searching = _searchOpen && _query.isNotEmpty;
    final grouped = _groupedByLeaf;
    final keep = grouped.keys.toSet();
    _sectionKeys.removeWhere((k, _) => !keep.contains(k));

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
                    keys: _circleKeys,
                    selected: _selectedCategory,
                    labelFor: _labelFor,
                    imageFor: _imageForCategory,
                    chipKeys: _chipKeys,
                    controller: _chipsController,
                    onSelected: _onCategoryTapped,
                  ),
              ],
            ),
          ),
          Expanded(
            child: searching
                ? _buildSearchList(_searchResults)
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
        final selected = _selectedCategory == entry.key ||
            (_selectedCategory == _allKey && index == 0);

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
                          color: sel ? AppColors.navy : Colors.transparent,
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
                                color: sel ? AppColors.navy : AppColors.muted,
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
                        color: sel ? AppColors.navy : AppColors.body,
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
