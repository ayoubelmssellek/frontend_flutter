import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/providers/age_verification_provider.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/services/age_verification_store.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/market_style.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/providers/product_browse_layout_provider.dart';
import 'package:food_app/widgets/age_gate_dialog.dart';
import 'package:food_app/widgets/bussness_profile/product_card.dart';
import 'package:food_app/widgets/bussness_profile/product_modal.dart';
import 'package:food_app/utils/whole_dirham.dart';

String _mTr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

/// Catalog is Carrefour-style when the shop belongs to supermarket/grocery type.
bool isMarketCatalog(
  List<dynamic> products, {
  Shop? shop,
  String? businessTypeName,
}) {
  final type = businessTypeName ?? shop?.businessType;
  if (isMarketStyleBusinessType(type)) return true;
  return false;
}

void openMarketProductModal(
  BuildContext context, {
  required Map<String, dynamic> product,
  required Shop shop,
  WidgetRef? ref,
  bool allowWhenClosed = false,
}) async {
  if (shop.requiresAgeVerification) {
    final verified = ref?.read(ageVerifiedProvider) ??
        await AgeVerificationStore.isVerified();
    if (!verified) {
      if (!context.mounted) return;
      final ok = await ensureAgeVerified(context, ref: ref);
      if (!ok) return;
    }
  }
  if (!context.mounted) return;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ProductModal(
      product: product,
      shop: shop,
      allowWhenClosed: allowWhenClosed,
    ),
  );
}

/// Marjane-style pill chips for market catalog.
class MarketCategoryPills extends StatelessWidget {
  const MarketCategoryPills({
    super.key,
    required this.categories,
    required this.selected,
    required this.onSelected,
    this.controller,
    this.chipKeys,
    this.offersKey = '__offers__',
  });

  final List<String> categories;
  final String selected;
  final ValueChanged<String> onSelected;
  final ScrollController? controller;
  final Map<String, GlobalKey>? chipKeys;
  final String offersKey;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        controller: controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final cat = categories[index];
          final sel = selected == cat;
          final isOffers = cat == offersKey;
          final label = cat == 'All'
              ? _mTr('common.all_categories', 'All')
              : isOffers
                  ? _mTr('common.offers', 'Offers')
                  : cat;

          final pill = Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => onSelected(cat),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: sel ? AppColors.appBar : const Color(0xFFF0F0F0),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    color: AppColors.ink,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ),
          );

          if (chipKeys == null) return pill;
          final key = chipKeys!.putIfAbsent(cat, GlobalKey.new);
          return KeyedSubtree(key: key, child: pill);
        },
      ),
    );
  }
}

/// Carrefour-style "Shop by category" 4-column grid.
class MarketShopByCategoryGrid extends StatelessWidget {
  const MarketShopByCategoryGrid({
    super.key,
    required this.grouped,
    required this.onCategoryTap,
  });

  final Map<String, List<dynamic>> grouped;
  final ValueChanged<String> onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final entries = grouped.entries.toList();
    if (entries.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _mTr('market_catalog.shop_by_category', 'Shop by category'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: entries.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 4,
              mainAxisSpacing: 12,
              crossAxisSpacing: 10,
              childAspectRatio: 0.72,
            ),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final imageUrl = _firstImage(entry.value);
              return InkWell(
                onTap: () => onCategoryTap(entry.key),
                borderRadius: BorderRadius.circular(14),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F3F3),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: imageUrl.isEmpty
                            ? const Icon(
                                Icons.category_outlined,
                                color: AppColors.muted,
                              )
                            : CustomNetworkImage(
                                imageUrl: imageUrl,
                                fit: BoxFit.cover,
                                placeholder: 'restaurant',
                              ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      entry.key,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  static String _firstImage(List<dynamic> products) {
    for (final p in products) {
      if (p is! Map) continue;
      final url = (p['product_image'] ?? p['image'])?.toString() ?? '';
      if (url.isNotEmpty) return url;
    }
    return '';
  }
}

/// Category title + chevron + products. Follows the saved one-row / two-row choice.
class MarketCategoryRail extends ConsumerWidget {
  const MarketCategoryRail({
    super.key,
    required this.title,
    required this.products,
    required this.shop,
    required this.onSeeAll,
  });

  final String title;
  final List<Map<String, dynamic>> products;
  final Shop shop;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (products.isEmpty) return const SizedBox.shrink();
    final layout = resolveProductBrowseLayout(
      ref.watch(productBrowseLayoutProvider),
      fallback: ProductBrowseLayout.grid,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 18, 10, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Material(
                color: const Color(0xFFEEEEEE),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onSeeAll,
                  child: const SizedBox(
                    width: 32,
                    height: 32,
                    child: Icon(Icons.chevron_right, size: 20),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (layout == ProductBrowseLayout.list)
          Column(
            children: [
              for (final product in products.take(6))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                  child: ProductCard(product: product, shop: shop),
                ),
            ],
          )
        else
          SizedBox(
            height: 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: products.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return SizedBox(
                  width: 132,
                  child: MarketProductTile(
                    product: products[index],
                    shop: shop,
                    compact: true,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

/// Category products. Follows the saved one-row / two-row choice.
class MarketProductGrid extends ConsumerWidget {
  const MarketProductGrid({
    super.key,
    required this.title,
    required this.products,
    required this.shop,
  });

  final String title;
  final List<Map<String, dynamic>> products;
  final Shop shop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = resolveProductBrowseLayout(
      ref.watch(productBrowseLayoutProvider),
      fallback: ProductBrowseLayout.grid,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toLowerCase().endsWith('.') ? title : '$title.',
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 14),
          if (layout == ProductBrowseLayout.list)
            Column(
              children: [
                for (final product in products)
                  ProductCard(product: product, shop: shop),
              ],
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: products.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 18,
                crossAxisSpacing: 14,
                childAspectRatio: 0.72,
              ),
              itemBuilder: (context, index) {
                return MarketProductTile(
                  product: products[index],
                  shop: shop,
                  compact: false,
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Flat grocery card: image, circular +, name — no fixed price for weighables.
class MarketProductTile extends ConsumerWidget {
  const MarketProductTile({
    super.key,
    required this.product,
    required this.shop,
    this.compact = true,
    this.promoLabel,
    this.allowWhenClosed = false,
  });

  final Map<String, dynamic> product;
  final Shop shop;
  final bool compact;
  /// Optional label under the image (e.g. "On offer" / "مدعوم").
  final String? promoLabel;
  /// Keep add enabled even when the shop schedule says closed.
  final bool allowWhenClosed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = allowWhenClosed || shop.isOpen;
    final name =
        product['product_name']?.toString() ??
        product['name']?.toString() ??
        _mTr('common.unknown_product', 'Unknown Product');
    final imageUrl =
        product['product_image']?.toString() ??
        product['image']?.toString() ??
        '';
    final variable = productIsVariablePrice(product);
    final cart = ref.watch(cartServiceProvider);
    final ageVerified = ref.watch(ageVerifiedProvider);
    final contentLocked = shop.requiresAgeVerification && !ageVerified;
    final qty = cart.getItemQuantity(
      product['id'].toString(),
      shop.id.toString(),
    );

    return InkWell(
      onTap: () => openMarketProductModal(
        context,
        product: product,
        shop: shop,
        ref: ref,
        allowWhenClosed: allowWhenClosed,
      ),
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: compact ? 118 : 148,
            width: double.infinity,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: imageUrl.isEmpty
                          ? const Icon(
                              Icons.image_outlined,
                              color: AppColors.muted,
                            )
                          : contentLocked
                              ? ImageFiltered(
                                  imageFilter: ImageFilter.blur(
                                    sigmaX: 10,
                                    sigmaY: 10,
                                  ),
                                  child: CustomNetworkImage(
                                    imageUrl: imageUrl,
                                    fit: BoxFit.cover,
                                    placeholder: 'restaurant',
                                  ),
                                )
                              : CustomNetworkImage(
                                  imageUrl: imageUrl,
                                  fit: BoxFit.cover,
                                  placeholder: 'restaurant',
                                ),
                    ),
                  ),
                ),
                if (contentLocked)
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_outline,
                      size: 22,
                      color: Colors.grey.shade700,
                    ),
                  ),
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: _AddCircleButton(
                    enabled: open,
                    quantity: qty,
                    onTap: () => openMarketProductModal(
                      context,
                      product: product,
                      shop: shop,
                      ref: ref,
                      allowWhenClosed: allowWhenClosed,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (promoLabel != null && promoLabel!.trim().isNotEmpty) ...[
            Text(
              promoLabel!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0D9488),
              ),
            ),
            const SizedBox(height: 2),
          ],
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 13 : 14,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
              height: 1.2,
            ),
          ),
          if (!variable) ...[
            const SizedBox(height: 4),
            Text(
              _fixedPriceLabel(product),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 12.5 : 13.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static String _fixedPriceLabel(Map<String, dynamic> product) {
    final finalP =
        double.tryParse(product['final_price']?.toString() ?? '') ?? 0;
    final price = double.tryParse(product['price']?.toString() ?? '') ?? 0;
    final value = finalP > 0 ? finalP : price;
    final currency = _mTr('common.currency', 'DH');
    return '${value.mad} $currency';
  }
}

class _AddCircleButton extends StatelessWidget {
  const _AddCircleButton({
    required this.enabled,
    required this.quantity,
    required this.onTap,
  });

  final bool enabled;
  final int quantity;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      elevation: 2,
      shadowColor: Colors.black26,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Center(
            child: quantity > 0
                ? Text(
                    '$quantity',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: enabled ? AppColors.ink : AppColors.mutedSoft,
                    ),
                  )
                : Icon(
                    Icons.add,
                    size: 20,
                    color: enabled ? AppColors.ink : AppColors.mutedSoft,
                  ),
          ),
        ),
      ),
    );
  }
}
