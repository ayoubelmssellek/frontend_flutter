import 'package:flutter/material.dart';
import 'package:food_app/models/client_order_model.dart';
import 'order_theme.dart';
import 'order_helpers.dart';

/// Professional order card widget for horizontal scrollable list
class OrderCard extends StatelessWidget {
  final ClientOrder order;
  final VoidCallback onTap;

  const OrderCard({super.key, required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final uniqueStores = getUniqueStores(order);
    final hasMultipleStores = uniqueStores.length > 1;
    final itemCount = _getDisplayItemCount(order);

    return Container(
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // TOP SECTION - Order Number & Status Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${orderTr('order.order', 'Order')} #${order.displayOrderId}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: black,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          getOrderStatusText(order.status),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: getOrderStatusColor(order.status),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: getOrderStatusColor(
                          order.status,
                        ).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        getOrderStatusIcon(order.status),
                        size: 16,
                        color: getOrderStatusColor(order.status),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),
                Divider(color: lightGrey, height: 1),
                const SizedBox(height: 12),

                // STORE NAME
                Row(
                  children: [
                    Icon(
                      Icons.storefront_rounded,
                      size: 14,
                      color: primaryYellow,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        uniqueStores.isNotEmpty
                            ? (hasMultipleStores
                                  ? '${uniqueStores.length} ${orderTr('order.stores', 'Stores')}'
                                  : uniqueStores.first)
                            : orderTr('order.store', 'Store'),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: black,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // ITEMS COUNT
                Row(
                  children: [
                    Icon(
                      Icons.shopping_bag_outlined,
                      size: 14,
                      color: greyText,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$itemCount ${itemCount > 1 ? orderTr('order.items', 'Items') : orderTr('common.items', 'Item')}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: greyText,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // DRIVER OR TIME INFO
                if (order.status == OrderStatus.accepted &&
                    order.deliveryDriver != null)
                  Row(
                    children: [
                      Icon(
                        Icons.delivery_dining_rounded,
                        size: 14,
                        color: Colors.green.shade700,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          order.deliveryDriver!.name,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.green.shade700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  )
                else if (order.createdAt != null)
                  Row(
                    children: [
                      Icon(Icons.schedule_rounded, size: 14, color: greyText),
                      const SizedBox(width: 6),
                      Text(
                        formatOrderDateTime(order.createdAt!),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: greyText,
                        ),
                      ),
                    ],
                  ),

                const SizedBox(height: 12),
                Divider(color: lightGrey, height: 1),
                const SizedBox(height: 12),

                // BOTTOM SECTION - Total Price + Arrow
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          orderTr('order.total', 'Total'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: greyText,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${order.totalPrice.toStringAsFixed(2)} ${orderTr('currency.dh', 'DH')}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: black,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primaryYellow.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.arrow_forward_ios_rounded,
                        size: 14,
                        color: primaryYellow,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int _getDisplayItemCount(ClientOrder order) {
    if (order.itemCount > 0) {
      return order.itemCount;
    }

    final items = order.items.values.toList();
    // Count purchased lines: regular products + pack parent rows.
    // Do not count included pack child rows.
    final purchasedLinesCount = items
        .where((item) => item.sourceType != 'pack_item')
        .length;

    if (purchasedLinesCount > 0) {
      return purchasedLinesCount;
    }

    return items.length;
  }
}
