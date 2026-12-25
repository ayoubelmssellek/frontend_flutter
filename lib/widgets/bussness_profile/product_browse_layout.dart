import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/providers/product_browse_layout_provider.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/bussness_profile/market_catalog.dart';
import 'package:food_app/widgets/bussness_profile/product_card.dart';

String _layoutTr(String key, String fallback) {
  try {
    final full = 'market_catalog.$key';
    final t = full.tr();
    return t == full ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

/// Two buttons: one product per row, or two products per row.
class ProductBrowseLayoutToggle extends ConsumerWidget {
  const ProductBrowseLayoutToggle({
    super.key,
    this.fallback = ProductBrowseLayout.list,
  });

  /// Layout this screen already uses before the client picks one.
  final ProductBrowseLayout fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = resolveProductBrowseLayout(
      ref.watch(productBrowseLayoutProvider),
      fallback: fallback,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _LayoutButton(
          icon: Icons.view_agenda_outlined,
          tooltip: _layoutTr('layout_one', 'One per row'),
          selected: layout == ProductBrowseLayout.list,
          onTap: () => ref
              .read(productBrowseLayoutProvider.notifier)
              .setLayout(ProductBrowseLayout.list),
        ),
        const SizedBox(width: 6),
        _LayoutButton(
          icon: Icons.grid_view_rounded,
          tooltip: _layoutTr('layout_two', 'Two per row'),
          selected: layout == ProductBrowseLayout.grid,
          onTap: () => ref
              .read(productBrowseLayoutProvider.notifier)
              .setLayout(ProductBrowseLayout.grid),
        ),
      ],
    );
  }
}

class _LayoutButton extends StatelessWidget {
  const _LayoutButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? AppColors.primary : const Color(0xFFF0F0F0),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(
              icon,
              size: 20,
              color: selected ? Colors.white : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

Map<String, dynamic> _asProductMap(dynamic product) {
  if (product is Map<String, dynamic>) return product;
  if (product is Map) return Map<String, dynamic>.from(product);
  return <String, dynamic>{};
}

/// Product list that follows the saved one-row / two-row choice.
class ProductBrowseProducts extends ConsumerWidget {
  const ProductBrowseProducts({
    super.key,
    required this.products,
    required this.shop,
    this.activeOffers = const <dynamic>[],
    this.padding = const EdgeInsets.symmetric(horizontal: 16),
    this.useMarketTiles = false,
    this.fallback = ProductBrowseLayout.list,
  });

  final List<dynamic> products;
  final Shop shop;
  final List<dynamic> activeOffers;
  final EdgeInsets padding;
  final bool useMarketTiles;
  final ProductBrowseLayout fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = resolveProductBrowseLayout(
      ref.watch(productBrowseLayoutProvider),
      fallback: fallback,
    );
    if (products.isEmpty) return const SizedBox.shrink();

    if (layout == ProductBrowseLayout.list) {
      return Column(
        children: [
          for (final product in products)
            Padding(
              padding: padding.add(const EdgeInsets.symmetric(vertical: 6)),
              child: ProductCard(
                product: _asProductMap(product),
                shop: shop,
                activeOffers: activeOffers,
              ),
            ),
        ],
      );
    }

    return Padding(
      padding: padding,
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: products.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: useMarketTiles ? 18 : 10,
          crossAxisSpacing: useMarketTiles ? 14 : 10,
          childAspectRatio: useMarketTiles ? 0.72 : 0.58,
        ),
        itemBuilder: (context, index) {
          final product = _asProductMap(products[index]);
          if (useMarketTiles) {
            return MarketProductTile(
              product: product,
              shop: shop,
              compact: false,
            );
          }
          return ProductCard(
            product: product,
            shop: shop,
            activeOffers: activeOffers,
            grid: true,
          );
        },
      ),
    );
  }
}

/// Same products as a scrolling sliver, for pages that already use slivers.
class ProductBrowseSliver extends ConsumerWidget {
  const ProductBrowseSliver({
    super.key,
    required this.products,
    required this.shop,
    this.activeOffers = const <dynamic>[],
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 28),
    this.useMarketTiles = false,
    this.fallback = ProductBrowseLayout.list,
  });

  final List<dynamic> products;
  final Shop shop;
  final List<dynamic> activeOffers;
  final EdgeInsets padding;
  final bool useMarketTiles;
  final ProductBrowseLayout fallback;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = resolveProductBrowseLayout(
      ref.watch(productBrowseLayoutProvider),
      fallback: fallback,
    );
    if (layout == ProductBrowseLayout.list) {
      return SliverPadding(
        padding: padding,
        sliver: SliverList(
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ProductCard(
                  product: _asProductMap(products[index]),
                  shop: shop,
                  activeOffers: activeOffers,
                ),
              );
            },
            childCount: products.length,
          ),
        ),
      );
    }

    return SliverPadding(
      padding: padding,
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: useMarketTiles ? 18 : 10,
          crossAxisSpacing: useMarketTiles ? 14 : 10,
          childAspectRatio: useMarketTiles ? 0.72 : 0.58,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) {
            final product = _asProductMap(products[index]);
            if (useMarketTiles) {
              return MarketProductTile(
                product: product,
                shop: shop,
                compact: false,
              );
            }
            return ProductCard(
              product: product,
              shop: shop,
              activeOffers: activeOffers,
              grid: true,
            );
          },
          childCount: products.length,
        ),
      ),
    );
  }
}
