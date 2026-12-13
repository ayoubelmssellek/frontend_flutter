// widgets/checkout/cart_items_widget.dart
import 'dart:math' as math;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/cart/services/cart_service.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/utils/whole_dirham.dart';


class CartItemsWidget extends ConsumerWidget {
  const CartItemsWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartService = ref.watch(cartServiceProvider);

    if (cartService.isEmpty) {
      return _buildEmptyCart();
    }

    final groupedCartItems = cartService.groupedFixedCartItems;

    if (groupedCartItems.isEmpty) {
      return _buildEmptyCart();
    }

    final storeIds = groupedCartItems.keys
        .map((id) => int.tryParse(id) ?? 0)
        .where((id) => id > 0)
        .toSet()
        .toList()
      ..sort();

    final shopsBatchAsync = ref.watch(
      businessesByIdsProvider(BusinessesByIdsArgs(storeIds)),
    );
    final latestShopsById = _extractLatestShopsById(shopsBatchAsync);

    return Column(
      children: [
        ...groupedCartItems.entries
            .map(
              (entry) => _buildRestaurantSection(
                context,
                entry.key,
                entry.value,
                ref,
                latestShopsById,
              ),
            )
            .toList(),
      ],
    );
  }

  Map<int, Shop> _extractLatestShopsById(
    AsyncValue<Map<String, dynamic>> shopsBatchAsync,
  ) {
    final map = <int, Shop>{};

    final result = shopsBatchAsync.valueOrNull;
    if (result == null || result['success'] != true) {
      return map;
    }

    final data = result['data'];
    if (data is! List) {
      return map;
    }

    for (final entry in data) {
      if (entry is Map) {
        final json = Map<String, dynamic>.from(entry);
        final id = int.tryParse(json['id']?.toString() ?? '') ?? 0;
        if (id > 0) {
          map[id] = Shop.fromJson(json);
        }
      }
    }

    return map;
  }

  Widget _buildEmptyCart() {
    return Padding(
      padding: const EdgeInsets.all(40.0),
      child: Column(
        children: [
          Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              color: white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(
              Icons.shopping_cart_outlined,
              size: 48,
              color: primaryYellow,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'cart.empty_cart'.tr(),
            style: const TextStyle(
              color: black,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'cart.empty_cart_description'.tr(),
            style: TextStyle(color: greyText, fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildRestaurantSection(
    BuildContext context,
    String businessOwnerId,
    List<Map<String, dynamic>> items,
    WidgetRef ref,
    Map<int, Shop> latestShopsById,
  ) {
    if (items.isEmpty) return const SizedBox.shrink();

    // Create Shop model from cart item data
    final fallbackShop = Shop.fromCartItem(items.first);
    final shop = latestShopsById[fallbackShop.id] ?? fallbackShop;

    // Calculate restaurant total including extras
    final restaurantTotal = items.fold(
      0.0,
      (sum, item) => sum + ((item['totalPrice'] as num?)?.toDouble() ?? 0.0),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildRestaurantHeader(context, shop, restaurantTotal, ref),
          ...items.map(
            (item) => _buildCartItem(context, item, ref, latestShopsById),
          ),
        ],
      ),
    );
  }

  Widget _buildRestaurantHeader(
    BuildContext context,
    Shop shop,
    double total,
    WidgetRef ref,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          _navigateToRestaurantProfile(context, ref, shop);
        },
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          topRight: Radius.circular(16),
        ),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                primaryYellow.withOpacity(0.1),
                accentYellow.withOpacity(0.05),
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.2),
                  shape: BoxShape.circle,
                ),
                child: ClipOval(
                  child: CustomNetworkImage(
                    imageUrl: shop.avatarImage ?? shop.coverImage ?? '',
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    placeholder: 'store',
                    errorBuilder: (context, error, stackTrace) {
                      return Icon(
                        Icons.storefront,
                        color: primaryYellow,
                        size: 20,
                      );
                    },
                  ),
                ),
              ),
              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      shop.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: black,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr('common.tap_to_add_more'),
                      style: TextStyle(fontSize: 11, color: greyText),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [secondaryRed, Color(0xFFE04B4B)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [
                    BoxShadow(
                      color: secondaryRed.withOpacity(0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  '${total.mad} ${'common.currency'.tr()}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCartItem(
    BuildContext context,
    Map<String, dynamic> item,
    WidgetRef ref,
    Map<int, Shop> latestShopsById,
  ) {
    final cartService = ref.read(cartServiceProvider);
    final String itemKey =
        item['unique_key']?.toString() ?? item['id']?.toString() ?? '';
    final int quantity =
        int.tryParse(item['quantity']?.toString() ?? '') ?? 0;
    final double basePrice =
        double.tryParse(item['price']?.toString() ?? '0.0') ?? 0.0;

    // Offer fields
    final bool hasOffer = () {
      final dynamic flag = item['has_offer'];
      if (flag is bool) return flag;
      if (flag is num) return flag != 0;
      if (flag is String) {
        final n = flag.toLowerCase().trim();
        return n == '1' || n == 'true' || n == 'yes';
      }
      final double disc = double.tryParse(item['discount_amount']?.toString() ?? '0') ?? 0;
      return disc > 0;
    }();
    final double originalPrice =
        double.tryParse(item['base_price']?.toString() ?? '0.0') ?? basePrice;
    final Map<String, dynamic>? offerData = () {
      final o = item['offer'];
      if (o is Map<String, dynamic>) return o;
      if (o is Map) return Map<String, dynamic>.from(o);
      return null;
    }();

    // Try all possible image keys - look for 'image' first since that's what CartService stores
    final String productImage =
        item['image']?.toString() ??
        item['product_image']?.toString() ??
        item['product_image_url']?.toString() ??
        '';

    final String productName =
        item['product_name']?.toString() ?? 'common.unknown_product'.tr();
    final double totalPrice = (item['totalPrice'] as num?)?.toDouble() ?? 0.0;
    final bool isPack =
      item['pack_id'] != null ||
      item['item_type']?.toString().toLowerCase() == 'pack';

    final selectedExtras = item['selected_extras'] as List<dynamic>? ?? [];
    final hasExtras = selectedExtras.isNotEmpty;
    final variablePrice = productIsVariablePrice(item);

    if (itemKey.isEmpty) {
      return const SizedBox.shrink();
    }

    // Create Shop model for navigation
    final fallbackShop = Shop.fromCartItem(item);
    final shop = latestShopsById[fallbackShop.id] ?? fallbackShop;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openCartLine(context, ref, shop, item, isPack),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: lightGrey),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () =>
                          _openCartLine(context, ref, shop, item, isPack),
                      borderRadius: BorderRadius.circular(10),
                      child: _buildProductImage(productImage, productName),
                    ),
                  ),
                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _openCartLine(
                              context,
                              ref,
                              shop,
                              item,
                              isPack,
                            ),
                            borderRadius: BorderRadius.circular(4),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                productName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: black,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              variablePrice
                                  ? budgetAmountLabel(totalPrice)
                                  : '${totalPrice.mad} ${'common.currency'.tr()}',
                              style: TextStyle(
                                color: variablePrice
                                    ? AppColors.primary
                                    : secondaryRed,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            if (!variablePrice &&
                                hasOffer &&
                                originalPrice > basePrice)
                              Text(
                                '${(originalPrice * quantity).mad} ${'common.currency'.tr()}',
                                style: const TextStyle(
                                  color: greyText,
                                  fontWeight: FontWeight.w500,
                                  fontSize: 11,
                                  decoration: TextDecoration.lineThrough,
                                  decorationColor: greyText,
                                ),
                              ),
                          ],
                        ),
                        if (hasOffer) ...[
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: _buildOfferChip(
                              offer: offerData,
                              discountAmount: double.tryParse(
                                    item['discount_amount']?.toString() ?? '0',
                                  ) ??
                                  0,
                              basePrice: originalPrice,
                              finalPrice: basePrice,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(width: 12),

                  Column(
                    mainAxisAlignment: MainAxisAlignment.start,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _buildQuantityControls(
                        cartService,
                        itemKey,
                        quantity,
                        item,
                      ),
                    ],
                  ),
                ],
              ),

              if (!isPack && hasExtras) ...[
                const SizedBox(height: 8),
                _buildExtrasSection(selectedExtras),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOfferChip({
    Map<String, dynamic>? offer,
    double discountAmount = 0,
    double basePrice = 0,
    double finalPrice = 0,
  }) {
    final offerType = offer?['type']?.toString() ?? 'percent';
    final offerValue = double.tryParse(offer?['value']?.toString() ?? '0') ?? 0;

    String discountLabel;
    if (offerType == 'percent' && offerValue > 0) {
      discountLabel = '-${offerValue.toStringAsFixed(0)}%';
    } else if (offerType == 'fixed' && offerValue > 0) {
      discountLabel = '-${offerValue.mad} ${'common.currency'.tr()}';
    } else if (discountAmount > 0) {
      discountLabel = '-${discountAmount.mad} ${'common.currency'.tr()}';
    } else if (basePrice > 0 && finalPrice < basePrice) {
      final computedPercent = ((basePrice - finalPrice) / basePrice) * 100;
      discountLabel = '-${computedPercent.toStringAsFixed(0)}%';
    } else {
      discountLabel = 'common.offers'.tr();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primary],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_offer_rounded, color: Colors.white, size: 12),
          const SizedBox(width: 4),
          Text(
            discountLabel,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductImage(String productImage, String productName) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: primaryYellow.withOpacity(0.1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Builder(
          builder: (context) {
            return CustomNetworkImage(
              imageUrl: productImage,
              width: 60,
              height: 60,
              fit: BoxFit.cover,
              placeholder: 'food',
              errorBuilder: (context, error, stackTrace) {
                return _buildFallbackImage(productName);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildFallbackImage(String productName) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: primaryYellow.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.restaurant_menu,
            size: 24,
            color: primaryYellow.withOpacity(0.5),
          ),
          const SizedBox(height: 4),
          Text(
            productName.isNotEmpty
                ? productName
                      .substring(0, math.min(1, productName.length))
                      .toUpperCase()
                : '?',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: primaryYellow,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuantityControls(
    CartService cartService,
    String itemKey,
    int quantity,
    Map<String, dynamic> item,
  ) {
    // Prepaid budget lines: qty is always 1 — no +/- (was misread as +1 DH).
    if (productIsVariablePrice(item)) {
      return IconButton(
        tooltip: tr('common.remove'),
        icon: Icon(Icons.delete_outline, color: greyText, size: 22),
        onPressed: () async {
          await cartService.removeItem(itemKey);
        },
        padding: const EdgeInsets.all(4),
        constraints: const BoxConstraints(
          minWidth: 36,
          minHeight: 36,
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: lightGrey),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.03),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(Icons.remove, color: greyText, size: 16),
            onPressed: () async {
              await cartService.decreaseQuantity(itemKey);
            },
            padding: const EdgeInsets.all(2),
            constraints: const BoxConstraints(
              minWidth: 30,
              maxWidth: 30,
              minHeight: 30,
              maxHeight: 30,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              formatProductAmount(quantity, item),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 12,
                color: black,
              ),
            ),
          ),
          IconButton(
            icon: Icon(Icons.add, color: secondaryRed, size: 16),
            onPressed: () async {
              await cartService.increaseQuantity(itemKey);
            },
            padding: const EdgeInsets.all(2),
            constraints: const BoxConstraints(
              minWidth: 30,
              maxWidth: 30,
              minHeight: 30,
              maxHeight: 30,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExtrasSection(List<dynamic> selectedExtras) {
    // Calculate total extras cost
    double extrasTotal = 0.0;
    for (final extra in selectedExtras) {
      final extraMap = extra is Map<String, dynamic>
          ? extra
          : Map<String, dynamic>.from(extra as Map);
      final bool extraHasOffer = () {
        final dynamic flag = extraMap['has_offer'];
        if (flag is bool) return flag;
        if (flag is num) return flag != 0;
        if (flag is String) {
          final normalized = flag.toLowerCase().trim();
          return normalized == '1' || normalized == 'true' || normalized == 'yes';
        }
        final disc = double.tryParse(extraMap['discount_amount']?.toString() ?? '0') ?? 0;
        return disc > 0;
      }();
      final extraPrice = extraHasOffer && extraMap['final_price'] != null
          ? double.tryParse(extraMap['final_price']?.toString() ?? '0.0') ?? 0.0
          : double.tryParse(extraMap['price']?.toString() ?? '0.0') ?? 0.0;
      final extraQuantity = extra['quantity'] ?? 1;
      extrasTotal += extraPrice * extraQuantity;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${'order_confirmation.extras'.tr()}:',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: greyText,
              ),
            ),
            if (extrasTotal > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '+${extrasTotal.mad} ${'common.currency'.tr()}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: primaryYellow,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        ...selectedExtras.map((extra) {
          final extraMap = extra is Map<String, dynamic>
              ? extra
              : Map<String, dynamic>.from(extra as Map);
          final extraName =
              extra['variant_name'] ??
              extra['product_name'] ??
              'common.extra'.tr();
          final bool extraHasOffer = () {
            final dynamic flag = extraMap['has_offer'];
            if (flag is bool) return flag;
            if (flag is num) return flag != 0;
            if (flag is String) {
              final normalized = flag.toLowerCase().trim();
              return normalized == '1' || normalized == 'true' || normalized == 'yes';
            }
            final disc = double.tryParse(extraMap['discount_amount']?.toString() ?? '0') ?? 0;
            return disc > 0;
          }();
          final extraPrice = extraHasOffer && extraMap['final_price'] != null
              ? double.tryParse(extraMap['final_price']?.toString() ?? '0.0') ?? 0.0
              : double.tryParse(extraMap['price']?.toString() ?? '0.0') ?? 0.0;
          final extraOriginalPrice =
              double.tryParse(extraMap['base_price']?.toString() ?? '0.0') ?? extraPrice;
          final extraQuantity = extra['quantity'] ?? 1;
          final extraTotal = extraPrice * extraQuantity;
          final extraOriginalTotal = extraOriginalPrice * extraQuantity;
          final Map<String, dynamic>? extraOffer = () {
            final o = extraMap['offer'];
            if (o is Map<String, dynamic>) return o;
            if (o is Map) return Map<String, dynamic>.from(o);
            return null;
          }();

          return Padding(
            padding: const EdgeInsets.only(left: 8, bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: secondaryRed,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$extraQuantity x $extraName',
                        style: TextStyle(fontSize: 11, color: greyText),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (extraHasOffer) ...[
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: _buildOfferChip(
                            offer: extraOffer,
                            discountAmount: double.tryParse(
                                  extraMap['discount_amount']?.toString() ?? '0',
                                ) ??
                                0,
                            basePrice: extraOriginalPrice,
                            finalPrice: extraPrice,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '+${extraTotal.mad} ${'common.currency'.tr()}',
                      style: TextStyle(
                        fontSize: 11,
                        color: primaryYellow,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (extraHasOffer && extraOriginalTotal > extraTotal)
                      Text(
                        '+${extraOriginalTotal.mad} ${'common.currency'.tr()}',
                        style: TextStyle(
                          fontSize: 10,
                          color: greyText,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        }).toList(),
      ],
    );
  }

  Future<Shop> _liveShop(WidgetRef ref, Shop fallback) async {
    if (fallback.id <= 0) return fallback;
    final result =
        await ref.read(authRepositoryProvider).getBusinessById(fallback.id);
    final data = result['data'];
    if (result['success'] == true && data is Map) {
      return Shop.fromJson(Map<String, dynamic>.from(data));
    }
    return fallback;
  }

  void _openCartLine(
    BuildContext context,
    WidgetRef ref,
    Shop shop,
    Map<String, dynamic> item,
    bool isPack,
  ) {
    if (isPack) {
      final packId = (item['pack_id'] ?? item['id'])?.toString() ?? '';
      _navigateToRestaurantProfile(
        context,
        ref,
        shop,
        packId: packId.isEmpty ? null : packId,
      );
      return;
    }
    _navigateToRestaurantProfileWithProduct(context, ref, shop, item);
  }

  Future<void> _navigateToRestaurantProfile(
    BuildContext context,
    WidgetRef ref,
    Shop shop, {
    String? packId,
  }) async {
    final live = await _liveShop(ref, shop);
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RestaurantProfile(
          shop: live,
          business: null,
          initialPackId: packId,
          initialSection: packId == null ? null : 1,
        ),
      ),
    );
  }

  Future<void> _navigateToRestaurantProfileWithProduct(
    BuildContext context,
    WidgetRef ref,
    Shop shop,
    Map<String, dynamic> item,
  ) async {
    final live = await _liveShop(ref, shop);
    if (!context.mounted) return;
    final name = item['product_name']?.toString() ?? item['name']?.toString() ?? '';
    final image = item['image']?.toString() ?? '';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RestaurantProfile(
          shop: live,
          initialProductId: item['id']?.toString(),
          initialProduct: {
            'id': item['id'],
            'product_name': name,
            'name': name,
            'image': image,
            'product_image': image,
            'price': item['price'],
            'final_price': item['final_price'] ?? item['price'],
            'base_price': item['base_price'] ?? item['price'],
            'has_offer': item['has_offer'] ?? false,
            'discount_amount': item['discount_amount'] ?? 0,
            'category_name': item['category_name'],
            'is_variable_price': item['is_variable_price'] ?? false,
            'unit': item['unit'],
          },
          business: null,
        ),
      ),
    );
  }
}
