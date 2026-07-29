// lib/widgets/bussness_profile/product_card.dart
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/providers/age_verification_provider.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/widgets/age_gate_dialog.dart';
import 'package:food_app/widgets/bussness_profile/product_modal.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_text_styles.dart';
import 'package:food_app/utils/product_pricing.dart';

class ProductCard extends ConsumerWidget {
  final Map<String, dynamic> product;
  final Shop shop;
  final List<dynamic> activeOffers;

  const ProductCard({
    super.key,
    required this.product,
    required this.shop,
    this.activeOffers = const <dynamic>[],
  });

  bool _hasChildProducts(Map<String, dynamic> product) {
    final childProducts = product['child_products'];
    return childProducts != null &&
        childProducts is List &&
        childProducts.isNotEmpty;
  }

  void _showProductModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ProductModal(product: product, shop: shop),
    );
  }

  Future<void> _onOpen(BuildContext context, WidgetRef ref) async {
    final locked =
        shop.requiresAgeVerification && !ref.read(ageVerifiedProvider);
    if (locked) {
      final ok = await ensureAgeVerified(context, ref: ref);
      if (!ok || !context.mounted) return;
    }
    if (!context.mounted) return;
    _showProductModal(context);
  }

  double _parsePrice(dynamic value) {
    return double.tryParse(value?.toString() ?? '0.0') ?? 0.0;
  }

  double _sellingPrice(Map<String, dynamic> product) {
    // Trust final_price even when 0 (100% off). Only fall back if has_offer is false
    // and final_price wasn't set (null/missing).
    if (_hasOffer(product) && product['final_price'] != null) {
      return _parsePrice(product['final_price']);
    }
    final finalPrice = _parsePrice(product['final_price']);
    if (finalPrice > 0) return finalPrice;
    return _parsePrice(product['price']);
  }

  double _basePrice(Map<String, dynamic> product) {
    final base = _parsePrice(product['base_price']);
    if (base > 0) return base;
    return _parsePrice(product['price']);
  }

  bool _hasOffer(Map<String, dynamic> product) {
    final dynamic flag = product['has_offer'];
    if (flag is bool) return flag;
    if (flag is num) return flag != 0;
    if (flag is String) {
      final normalized = flag.toLowerCase().trim();
      return normalized == '1' || normalized == 'true' || normalized == 'yes';
    }
    return _parsePrice(product['discount_amount']) > 0;
  }

  Widget _buildOfferBadge(Map<String, dynamic> product) {
    final offerData = product['offer'];
    Map<String, dynamic>? offer;
    if (offerData is Map<String, dynamic>) {
      offer = offerData;
    } else if (offerData is Map) {
      offer = Map<String, dynamic>.from(offerData);
    }

    final offerType = offer?['type']?.toString() ?? 'percent';
    final offerValue = double.tryParse(offer?['value']?.toString() ?? '0') ?? 0;
    final discountAmount = _parsePrice(product['discount_amount']);

    String label;
    if (offerType == 'percent' && offerValue > 0) {
      label = '-${offerValue.toStringAsFixed(0)}%';
    } else if (discountAmount > 0) {
      final base = _basePrice(product);
      if (base > 0) {
        label = '-${(discountAmount / base * 100).toStringAsFixed(0)}%';
      } else {
        label = '-${discountAmount.toStringAsFixed(0)}';
      }
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primary],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isBusinessOpen = shop.isOpen;
    final cartService = ref.watch(cartServiceProvider);
    final ageVerified = ref.watch(ageVerifiedProvider);
    final contentLocked = shop.requiresAgeVerification && !ageVerified;
    final String productId = product['id'].toString();
    final String businessOwnerId = shop.id.toString();
    final int quantity = cartService.getItemQuantity(
      productId,
      businessOwnerId,
    );

    final sellingPrice = _sellingPrice(product);
    final basePrice = _basePrice(product);
    final variablePrice = productIsVariablePrice(product);
    final hasOffer =
        !variablePrice && _hasOffer(product) && basePrice > sellingPrice;
    final productName =
        product['product_name'] ?? product['name'] ?? 'Unknown Product';
    final categoryName = product['category_name'] ?? 'General';
    final imageUrl =
        product['product_image']?.toString() ??
        product['image']?.toString() ??
        '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: isBusinessOpen ? () => _onOpen(context, ref) : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Product Image
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: Colors.grey.shade50,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: contentLocked
                            ? ImageFiltered(
                                imageFilter: ImageFilter.blur(
                                  sigmaX: 8,
                                  sigmaY: 8,
                                ),
                                child: CustomNetworkImage(
                                  imageUrl: imageUrl,
                                  width: 80,
                                  height: 80,
                                  fit: BoxFit.cover,
                                  placeholder: 'restaurant',
                                ),
                              )
                            : CustomNetworkImage(
                                imageUrl: imageUrl,
                                width: 80,
                                height: 80,
                                fit: BoxFit.cover,
                                placeholder: 'restaurant',
                              ),
                      ),
                    ),
                    if (contentLocked)
                      Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.lock_outline,
                          size: 20,
                          color: Colors.grey.shade700,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: 16),

                // Product Details
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  productName,
                                  style: AppTextStyles.cairo(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                    color: Colors.black,
                                    height: 1.3,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  categoryName,
                                  style: AppTextStyles.cairo(
                                    color: Colors.grey.shade600,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (variablePrice)
                                Text(
                                  variablePriceLabel(unit: productUnit(product)),
                                  textAlign: TextAlign.end,
                                  style: AppTextStyles.cairo(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                    color: AppColors.primary,
                                  ),
                                )
                              else ...[
                                Text(
                                  '${sellingPrice.toStringAsFixed(2)} DH',
                                  style: AppTextStyles.cairo(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                    color: AppColors.primary,
                                  ),
                                ),
                                if (hasOffer)
                                  Text(
                                    '${basePrice.toStringAsFixed(2)} DH',
                                    style: AppTextStyles.cairo(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ).copyWith(
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                if (hasOffer) _buildOfferBadge(product),
                              ],
                            ],
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // Description (if available)
                      if (product['description'] != null &&
                          product['description'].toString().isNotEmpty)
                        Column(
                          children: [
                            Text(
                              product['description'].toString(),
                              style: TextStyle(
                                color: Colors.grey.shade600,
                                fontSize: 13,
                                height: 1.4,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),

                      // Plus Icon or Quantity Selector (fixed-price only)
                      if (!variablePrice)
                        _buildQuickAction(
                          productId,
                          businessOwnerId,
                          quantity,
                          isBusinessOpen,
                          context,
                          ref,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickAction(
    String productId,
    String businessOwnerId,
    int quantity,
    bool isBusinessOpen,
    BuildContext context,
    WidgetRef ref,
  ) {
    final cartService = ref.read(cartServiceProvider);

    if (quantity > 0) {
      // Show quantity selector if item is in cart
      return Container(
        width: 120,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              icon: const Icon(Icons.remove, size: 16, color: Colors.white),
              onPressed: isBusinessOpen
                  ? () async {
                      final uniqueKey = '${productId}_$businessOwnerId';
                      await cartService.decreaseQuantity(uniqueKey);
                    }
                  : null,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, maxWidth: 32),
            ),
            Text(
              quantity.toString(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add, size: 16, color: Colors.white),
              onPressed: isBusinessOpen
                  ? () async {
                      final uniqueKey = '${productId}_$businessOwnerId';
                      await cartService.increaseQuantity(uniqueKey);
                    }
                  : null,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, maxWidth: 32),
            ),
          ],
        ),
      );
    } else {
      // Show plus icon if item is not in cart
      return Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: isBusinessOpen ? AppColors.primary : Colors.grey.shade300,
          borderRadius: BorderRadius.circular(18),
        ),
        child: IconButton(
          icon: Icon(
            Icons.add,
            size: 18,
            color: isBusinessOpen ? Colors.white : Colors.grey.shade500,
          ),
          onPressed:
              isBusinessOpen ? () => _onOpen(context, ref) : null,
          padding: EdgeInsets.zero,
        ),
      );
    }
  }
}
