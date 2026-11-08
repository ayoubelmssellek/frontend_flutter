import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/bussness_profile/market_catalog.dart';

String _browseTr(String key, String fallback) {
  try {
    final full = 'market_catalog.$key';
    final t = full.tr();
    return t == full ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

String _hubKeyOf(Map<String, dynamic> p) {
  final parent = (p['parent_category_name']?.toString() ?? '').trim();
  if (parent.isNotEmpty) return parent;
  return (p['category_name']?.toString() ?? '').trim();
}

String _leafKeyOf(Map<String, dynamic> p) {
  return (p['category_name']?.toString() ?? '').trim();
}

/// Full category browse: hub category tabs + subcategory chips + products.
class MarketCategoryBrowsePage extends ConsumerStatefulWidget {
  const MarketCategoryBrowsePage({
    super.key,
    required this.shop,
    required this.products,
    required this.initialCategory,
    this.offersKey = '__offers__',
    this.initialSearchOpen = false,
  });

  final Shop shop;
  final List<Map<String, dynamic>> products;
  final String initialCategory;
  final String offersKey;
  final bool initialSearchOpen;

  @override
  ConsumerState<MarketCategoryBrowsePage> createState() =>
      _MarketCategoryBrowsePageState();
}

class _MarketCategoryBrowsePageState
    extends ConsumerState<MarketCategoryBrowsePage> {
  late String _selectedCategory;
  String? _selectedSubFilter;
  bool _searchOpen = false;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    final cats = _categoryTabs();
    _selectedCategory = _resolveInitialHub(cats);
    _searchOpen = widget.initialSearchOpen;
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim();
      if (q == _query) return;
      setState(() => _query = q);
    });
  }

  /// Map leaf / "All" into a hub tab so parent→child links work like other stores.
  String _resolveInitialHub(List<String> hubs) {
    final initial = widget.initialCategory.trim();
    if (initial.isEmpty || initial.toLowerCase() == 'all') {
      return hubs.isNotEmpty ? hubs.first : initial;
    }
    if (hubs.contains(initial)) return initial;

    // Tapped a leaf category name → open its parent hub.
    for (final p in widget.products) {
      final leaf = _leafKeyOf(p);
      if (leaf != initial) continue;
      final hub = _hubKeyOf(p);
      if (hub.isNotEmpty && hubs.contains(hub)) return hub;
    }
    return hubs.isNotEmpty ? hubs.first : initial;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<String> _categoryTabs() {
    final order = <String>[];
    final seen = <String>{};
    for (final p in widget.products) {
      final hub = _hubKeyOf(p);
      if (hub.isEmpty || hub.toLowerCase() == 'extra') continue;
      if (seen.add(hub)) order.add(hub);
    }
    final hasOffers = widget.products.any(_hasOffer);
    if (hasOffers) {
      return [widget.offersKey, ...order];
    }
    return order;
  }

  bool _hasOffer(Map<String, dynamic> product) {
    final flag = product['has_offer'];
    if (flag is bool && flag) return true;
    if (flag is num && flag != 0) return true;
    if (flag is String) {
      final n = flag.toLowerCase().trim();
      if (n == '1' || n == 'true' || n == 'yes') return true;
    }
    final discount =
        double.tryParse(product['discount_amount']?.toString() ?? '0') ?? 0;
    return discount > 0;
  }

  /// Subcategories (= leaf category names) inside the selected hub category.
  List<String> _subFiltersForCategory(String hubCategory) {
    if (hubCategory == widget.offersKey) return const [];
    final seen = <String>{};
    final out = <String>[];
    for (final p in widget.products) {
      if (_hubKeyOf(p) != hubCategory) continue;
      final leaf = _leafKeyOf(p);
      if (leaf.isEmpty) continue;
      // Only show as sub when it differs from hub (parent/child case),
      // or when there are multiple leafs under this hub.
      if (seen.add(leaf)) out.add(leaf);
    }
    if (out.length <= 1 && out.isNotEmpty && out.first == hubCategory) {
      return const [];
    }
    return out;
  }

  List<Map<String, dynamic>> _productsForCategory(
    String hubCategory, {
    required bool applySub,
  }) {
    Iterable<Map<String, dynamic>> list = widget.products;
    if (hubCategory == widget.offersKey) {
      list = list.where(_hasOffer);
    } else {
      list = list.where((p) => _hubKeyOf(p) == hubCategory);
    }
    if (applySub &&
        _selectedSubFilter != null &&
        _selectedSubFilter!.isNotEmpty) {
      list = list.where((p) => _leafKeyOf(p) == _selectedSubFilter);
    }
    if (_query.isNotEmpty) {
      final q = _query.toLowerCase();
      list = list.where((p) {
        final name =
            (p['product_name'] ?? p['name'])?.toString().toLowerCase() ?? '';
        return name.contains(q);
      });
    }
    return list.toList();
  }

  void _selectCategory(String cat) {
    setState(() {
      _selectedCategory = cat;
      _selectedSubFilter = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = _categoryTabs();
    final subs = _subFiltersForCategory(_selectedCategory);
    final products = _productsForCategory(_selectedCategory, applySub: true);
    final titleLabel = _selectedCategory == widget.offersKey
        ? _browseTr('offers', 'Offers')
        : (_selectedSubFilter ?? _selectedCategory);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppChrome.bar(
        title: Text(widget.shop.name),
        actions: [
          IconButton(
            icon: Icon(_searchOpen ? Icons.close : Icons.search_rounded),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) {
                  _searchCtrl.clear();
                  _query = '';
                }
              });
            },
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: TextField(
                controller: _searchCtrl,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: _browseTr('search_products', 'Search products'),
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: const Color(0xFFF5F5F5),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
          _CategoryUnderlineTabs(
            categories: tabs,
            selected: _selectedCategory,
            offersKey: widget.offersKey,
            onSelected: _selectCategory,
          ),
          if (subs.isNotEmpty)
            _SubFilterChips(
              filters: subs,
              selected: _selectedSubFilter,
              showAllChip: true,
              onSelected: (v) {
                setState(() {
                  // null = All
                  _selectedSubFilter = v;
                });
              },
            ),
          Expanded(
            child: products.isEmpty
                ? Center(
                    child: Text(
                      _browseTr('no_products', 'No products in this category'),
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  )
                : CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: Text(
                            titleLabel,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                        sliver: SliverGrid(
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 18,
                            crossAxisSpacing: 14,
                            childAspectRatio: 0.72,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              return MarketProductTile(
                                product: products[index],
                                shop: widget.shop,
                                compact: false,
                              );
                            },
                            childCount: products.length,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _CategoryUnderlineTabs extends StatelessWidget {
  const _CategoryUnderlineTabs({
    required this.categories,
    required this.selected,
    required this.onSelected,
    required this.offersKey,
  });

  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelected;
  final String offersKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final cat = categories[index];
          final sel = cat == selected;
          final label = cat == offersKey
              ? _browseTr('offers', 'Offers')
              : cat;
          return InkWell(
            onTap: () => onSelected(cat),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: sel ? AppColors.ink : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w500,
                  color: AppColors.ink,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SubFilterChips extends StatelessWidget {
  const _SubFilterChips({
    required this.filters,
    required this.selected,
    required this.onSelected,
    this.showAllChip = false,
  });

  final List<String> filters;
  final String? selected;
  final ValueChanged<String?> onSelected;
  final bool showAllChip;

  @override
  Widget build(BuildContext context) {
    final items = showAllChip ? <String?>[null, ...filters] : filters.cast<String?>();
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final f = items[index];
          final sel = selected == f;
          final label = f ?? _browseTr('all', 'All');
          return Material(
            color: sel ? AppColors.appBar : const Color(0xFFF0F0F0),
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => onSelected(f),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
