import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/models/client_order_model.dart';
import 'order_theme.dart';
import 'order_helpers.dart';
import 'order_card.dart';
import 'client_order_details_page.dart';

/// Main orders section widget displayed on home page
class OrdersSection extends ConsumerStatefulWidget {
  const OrdersSection({super.key});

  @override
  ConsumerState<OrdersSection> createState() => _OrdersSectionState();
}

class _OrdersSectionState extends ConsumerState<OrdersSection> {
  @override
  Widget build(BuildContext context) {
    final clientOrdersAsync = ref.watch(activeClientOrdersProvider);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final cardsHeight = (260 + ((textScale - 1.0) * 96)).clamp(260.0, 360.0);

    return clientOrdersAsync.when(
      data: (orders) {
        if (orders.isEmpty) {
          return const SizedBox.shrink();
        }

        final activeOrders = orders;

        if (activeOrders.isEmpty) {
          return const SizedBox.shrink();
        }

        return Container(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  orderTr('home_page.active_orders', 'Active Orders'),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: black,
                    letterSpacing: -0.5,
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // Horizontal scrollable list of order cards
              SizedBox(
                height: cardsHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  itemCount: activeOrders.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final order = activeOrders[index];
                    return SizedBox(
                      width: 280,
                      child: OrderCard(
                        order: order,
                        onTap: () => _showOrderDetails(order),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (err, stack) => const SizedBox.shrink(),
    );
  }

  /// Navigate to full-page order details
  void _showOrderDetails(ClientOrder order) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => OrderDetailsPage(
          order: order,
          getUniqueStores: getUniqueStores,
          buildOrderItem: _buildOrderItem,
        ),
      ),
    );
  }

  /// Build individual order item widget
  Widget _buildOrderItem(ClientOrderItem item, bool showStoreName) {
    final isPackChild = item.sourceType == 'pack_item';
    final showPricing = !isPackChild;
    final hasUnitDiscount =
        item.baseUnitPrice > 0 && item.baseUnitPrice > item.finalUnitPrice;
    final hasLineDiscount = item.lineDiscountAmount > 0;
    final itemDiscountPercent = hasUnitDiscount
        ? (((item.baseUnitPrice - item.finalUnitPrice) / item.baseUnitPrice) * 100)
              .round()
        : 0;
    final showBusinessName =
        showStoreName &&
        item.businessName.trim().isNotEmpty &&
      !isUnknownStoreName(item.businessName);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Product Image
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: greyBg,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: item.productImage.isNotEmpty
                      ? CustomNetworkImage(
                          imageUrl: item.productImage,
                          width: 60,
                          height: 60,
                          fit: BoxFit.cover,
                          placeholder: 'default',
                        )
                      : const Icon(Icons.fastfood, color: Color(0xFFCCCCCC)),
                ),
              ),

              const SizedBox(width: 12),

              // Product Details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Product Name
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: black,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),

                    const SizedBox(height: 4),

                    // Business/Store Name
                    if (showBusinessName)
                      Text(
                        item.businessName,
                        style: TextStyle(fontSize: 11, color: greyText),
                      ),

                    const SizedBox(height: 6),

                    // Price & Quantity
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showPricing) ...[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '${item.unitPrice.toStringAsFixed(2)} ${orderTr('currency.dh', 'DH')}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: primaryYellow,
                                      ),
                                    ),
                                    if (hasUnitDiscount)
                                      Text(
                                        '${item.baseUnitPrice.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: greyText,
                                          decoration: TextDecoration.lineThrough,
                                        ),
                                      ),
                                  ],
                                ),
                                if (hasLineDiscount)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '${orderTr('order.offer_applied', 'Offer applied')} • -${item.lineDiscountAmount.toStringAsFixed(2)} ${orderTr('currency.dh', 'DH')} (${itemDiscountPercent > 0 ? '-$itemDiscountPercent%' : '-0%'})',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.green.shade700,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            '${item.quantity}x',
                            style: const TextStyle(fontSize: 12, color: greyText),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${item.subtotal.toStringAsFixed(2)} ${orderTr('currency.dh', 'DH')}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: black,
                            ),
                          ),
                        ] else
                          Text(
                            orderTr('order.included_in_pack', 'Included in pack'),
                            style: TextStyle(fontSize: 12, color: greyText),
                          ),
                      ],
                    ),

                    if (showPricing && item.extras != null && item.extras!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: greyBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: lightGrey),
                        ),
                        child: Column(
                          children: item.extras!.values
                              .map(_buildOrderExtra)
                              .toList(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(color: lightGrey, height: 1),
        ],
      ),
    );
  }

  Widget _buildOrderExtra(ClientOrderExtra extra) {
    final hasDiscount =
        extra.baseUnitPrice > 0 && extra.baseUnitPrice > extra.finalUnitPrice;
    final baseTotal = extra.baseUnitPrice * extra.quantity;
    final extraDiscountPercent = hasDiscount
        ? (((extra.baseUnitPrice - extra.finalUnitPrice) / extra.baseUnitPrice) * 100)
              .round()
        : 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '+ ${extra.productName} (${extra.quantity}x)',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: black,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            '+${extra.subtotal.toStringAsFixed(2)} ${orderTr('currency.dh', 'DH')}${extraDiscountPercent > 0 ? ' (-$extraDiscountPercent%)' : ''}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF4CAF50),
            ),
          ),
          if (hasDiscount)
            Padding(
              padding: const EdgeInsets.only(left: 5),
              child: Text(
                '+${baseTotal.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 10,
                  color: greyText,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
