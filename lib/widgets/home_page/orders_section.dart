import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/models/client_order_model.dart';
import 'order_theme.dart';
import 'order_helpers.dart';
import 'order_card.dart';
import 'order_details_page.dart';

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
                      children: [
                        if (showPricing) ...[
                          Text(
                            '${item.price.toStringAsFixed(2)} ${orderTr('currency.dh', 'DH')}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: primaryYellow,
                            ),
                          ),
                          Text(
                            '${orderTr('common.items', 'Item')}: ${item.quantity}',
                            style: TextStyle(fontSize: 12, color: greyText),
                          ),
                        ] else
                          Text(
                            orderTr('order.included_in_pack', 'Included in pack'),
                            style: TextStyle(fontSize: 12, color: greyText),
                          ),
                      ],
                    ),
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
}
