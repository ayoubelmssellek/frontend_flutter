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

/// Carrefour-style full category browse (opened from market “show more” chevron).
class MarketCategoryBrowsePage extends ConsumerStatefulWidget {
  const MarketCategoryBrowsePage({
    super.key,
    required this.shop,
    required this.products,
    required this.initialCategory,
    this.offersKey = '__offers__',
  });

  final Shop shop;
  final List<Map<String, dynamic>> products;
  final String initialCategory;
  final String offersKey;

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
    _selectedCategory = cats.contains(widget.initialCategory)
        ? widget.initialCategory
        : (cats.isNotEmpty ? cats.first : widget.initialCategory);
    _searchCtrl.addListener(() {
      final q = _searchCtrl.text.trim();
      if (q == _query) return;
      setState(() => _query = q);
    });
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
      final name = (p['category_name']?.toString() ?? '').trim();
      if (name.isEmpty || name.toLowerCase() == 'extra') continue;
      if (seen.add(name)) order.add(name);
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

  String _subFilterOf(Map<String, dynamic> p) {
    for (final key in [
      'subcategory_name',
      'sub_category',
      'subcategory',
      'product_group',
      'group_name',
      'tag',
    ]) {
      final v = p[key]?.toString().trim() ?? '';
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  List<String> _subFiltersForCategory(String category) {
    final seen = <String>{};
    final out = <String>[];
    for (final p in _productsForCategory(category, applySub: false)) {
      final sub = _subFilterOf(p);
      if (sub.isEmpty) continue;
      if (seen.add(sub)) out.add(sub);
    }
    return out;
  }

  List<Map<String, dynamic>> _productsForCategory(
    String category, {
    required bool applySub,
  }) {
    Iterable<Map<String, dynamic>> list = widget.products;
    if (category == widget.offersKey) {
      list = list.where(_hasOffer);
    } else {
      list = list.where(
        (p) => (p['category_name']?.toString() ?? '') == category,
      );
    }
    if (applySub &&
        _selectedSubFilter != null &&
        _selectedSubFilter!.isNotEmpty) {
      list = list.where((p) => _subFilterOf(p) == _selectedSubFilter);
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
        : _selectedCategory;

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
              onSelected: (v) {
                setState(() {
                  _selectedSubFilter = _selectedSubFilter == v ? null : v;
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
  });

  final List<String> filters;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final f = filters[index];
          final sel = selected == f;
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
                  f,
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
