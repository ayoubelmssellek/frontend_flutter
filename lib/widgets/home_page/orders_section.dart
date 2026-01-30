import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/models/client_order_model.dart';

// Color Palette
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class OrdersSection extends ConsumerStatefulWidget {
  final VoidCallback onViewAllOrders;

  const OrdersSection({
    super.key,
    required this.onViewAllOrders,
  });

  @override
  ConsumerState<OrdersSection> createState() => _OrdersSectionState();
}

class _OrdersSectionState extends ConsumerState<OrdersSection> {
  @override
  Widget build(BuildContext context) {
    final clientOrdersAsync = ref.watch(clientOrdersProvider);
    
    return clientOrdersAsync.when(
      data: (orders) {
        if (orders == null || orders.isEmpty) {
          return const SizedBox.shrink();
        }
        
        final activeOrders = orders.where((order) => 
          order != null &&
          !order.isEmpty && 
          (order.status == OrderStatus.pending || order.status == OrderStatus.accepted)
        ).toList();

        if (activeOrders.isEmpty) {
          return const SizedBox.shrink();
        }
        
        return _buildOrdersSectionContent(activeOrders);
      },
      loading: () => const SizedBox.shrink(),
      error: (error, stack) => const SizedBox.shrink(),
    );
  }

  Widget _buildOrdersSectionContent(List<ClientOrder> activeOrders) {
    if (activeOrders.isEmpty) {
      return const SizedBox.shrink();
    }
    
    return Container(
      margin: const EdgeInsets.only(top: 16, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _tr('home_page.active_orders', 'الطلبات النشطة'),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: black,
                    letterSpacing: -0.5,
                  ),
                ),
                TextButton(
                  onPressed: widget.onViewAllOrders,
                  style: TextButton.styleFrom(
                    foregroundColor: secondaryRed,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _tr('home_page.view_all', 'عرض الكل'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.arrow_forward_ios_rounded, size: 12),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 12),
          
          // Orders List
          SizedBox(
            height: 160,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: activeOrders.length,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              physics: const BouncingScrollPhysics(),
              itemBuilder: (context, index) {
                final order = activeOrders[index];
                return Padding(
                  padding: EdgeInsets.only(right: index < activeOrders.length - 1 ? 12 : 0),
                  child: _buildCompactOrderCard(order),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // Helper method to get unique store names from order
  List<String> _getUniqueStores(ClientOrder order) {
    final storeNames = <String>{};
    
    // Add the main business name
    if (order.restaurantName != null && order.restaurantName!.isNotEmpty) {
      storeNames.add(order.restaurantName!);
    }
    
    // Add all business names from items
    for (final item in order.items.values) {
      if (item != null && item.businessName.isNotEmpty) {
        storeNames.add(item.businessName);
      }
    }
    
    return storeNames.toList();
  }

  Widget _buildCompactOrderCard(ClientOrder order) {
    final firstItem = order.items.isNotEmpty && order.items.values.first != null 
        ? order.items.values.first 
        : null;
    final uniqueStores = _getUniqueStores(order);
    final hasMultipleStores = uniqueStores.length > 1;
    
    return Material(
      color: white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => _showOrderDetails(order),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 300,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: lightGrey, width: 1.5),
            gradient: LinearGradient(
              colors: [
                white,
                _getStatusColor(order.status).withOpacity(0.03),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row - Order ID + Route Icon + Status
              Row(
                children: [
                  // Order ID
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _getStatusColor(order.status).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '#${order.id}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _getStatusColor(order.status),
                      ),
                    ),
                  ),
                  
                  const SizedBox(width: 6),
                  
                  // Route/Delivery Icon
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: primaryYellow.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.two_wheeler_rounded,
                          size: 14,
                          color: primaryYellow,
                        ),
                        const SizedBox(width: 3),
                        Icon(
                          Icons.arrow_forward,
                          size: 10,
                          color: primaryYellow,
                        ),
                      ],
                    ),
                  ),
                  
                  const Spacer(),
                  
                  // Status Badge
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _getStatusColor(order.status),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: _getStatusColor(order.status).withOpacity(0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _getStatusIcon(order.status),
                          size: 11,
                          color: white,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _getStatusText(order.status),
                          style: const TextStyle(
                            color: white,
                            fontWeight: FontWeight.w700,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 10),
              
              // Store(s) Display
              if (uniqueStores.isNotEmpty) ...[
                if (hasMultipleStores)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: secondaryRed.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: secondaryRed.withOpacity(0.2),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.storefront_rounded,
                          size: 14,
                          color: secondaryRed,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${uniqueStores.length} ${_tr('order.stores', 'متاجر')}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: secondaryRed,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 10,
                          color: secondaryRed,
                        ),
                      ],
                    ),
                  )
                else
                  Row(
                    children: [
                      Icon(Icons.store_rounded, size: 13, color: greyText),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          uniqueStores.first,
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
              ],
              
              const SizedBox(height: 8),
              
              // Delivery Driver Info - Show when order is ACCEPTED and driver assigned
              if (order.status == OrderStatus.accepted && order.deliveryDriver != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.delivery_dining_rounded,
                        size: 12,
                        color: Colors.green.shade700,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          order.deliveryDriver!.name,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.green.shade700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              
              const Spacer(),
              
              // Bottom Row - Item Preview + Price
              Row(
                children: [
                  if (firstItem != null) ...[
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: greyBg,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: firstItem.productImage.isNotEmpty
                            ? CustomNetworkImage(
                                imageUrl: firstItem.productImage,
                                width: 36,
                                height: 36,
                                fit: BoxFit.cover,
                                placeholder: 'default',
                              )
                            : const Icon(Icons.fastfood, size: 18, color: Color(0xFFCCCCCC)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            firstItem.productName,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: black,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (order.items.length > 1)
                            Text(
                              '+ ${order.items.length - 1} ${_tr('order.more', 'المزيد')}',
                              style: TextStyle(
                                fontSize: 10,
                                color: secondaryRed,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  
                  const SizedBox(width: 8),
                  
                  // Price
                  Text(
                    '${order.totalPrice.toStringAsFixed(0)} ${_tr('currency.dh', 'د.م')}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: secondaryRed,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showOrderDetails(ClientOrder order) {
    final allStores = _getUniqueStores(order);
    final hasMultipleStores = allStores.length > 1;
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_tr('order.order', 'الطلب')} #${order.id}',
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: black,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatDetailedTime(order.createdAt),
                          style: TextStyle(
                            fontSize: 12,
                            color: greyText,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: _getStatusColor(order.status),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _getStatusText(order.status),
                        style: const TextStyle(
                          color: white,
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    // ✅ ADDED: Additional Notes Display (if available)
                    if (order.hasNotes) ...[
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.orange.shade100,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: Colors.orange.shade100,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.note_rounded,
                                    size: 18,
                                    color: Colors.orange.shade700,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _tr('order.additional_notes', 'ملاحظات إضافية'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.orange.shade700,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        order.notes!,
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: Colors.orange.shade900,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    
                    // Multiple Stores Display
                    if (hasMultipleStores)
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: secondaryRed.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: secondaryRed.withOpacity(0.2),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: secondaryRed.withOpacity(0.2),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.storefront_rounded,
                                    size: 18,
                                    color: secondaryRed,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _tr('order.stores', 'المتاجر'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: greyText,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      ...allStores.map((store) => Padding(
                                        padding: const EdgeInsets.only(bottom: 4),
                                        child: Text(
                                          '• $store',
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: black,
                                          ),
                                        ),
                                      )).toList(),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      )
                    else if (allStores.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: greyBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: secondaryRed.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(Icons.store_rounded, color: secondaryRed, size: 20),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _tr('order.store','المتجر'),
                                    style: TextStyle(fontSize: 11, color: greyText),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    allStores.first,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: black,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    
                    // Delivery Driver Info - Only when ACCEPTED
                    if (order.status == OrderStatus.accepted && order.deliveryDriver != null)
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.green.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                Icons.delivery_dining_rounded,
                                color: Colors.green.shade700,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _tr('order.delivery_driver', 'سائق التوصيل'),
                                    style: TextStyle(fontSize: 11, color: greyText),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    order.deliveryDriver!.name,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: black,
                                    ),
                                  ),
                                  // Show accepted date if available
                                  if (order.acceptedDate != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      '${_tr('order.accepted_at', 'تم القبول في')} ${_formatDetailedTime(order.acceptedDate!)}',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.green.shade700,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    
                    // Items
                    Text(
                      _tr('order.items', 'العناصر'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: black,
                      ),
                    ),
                    const SizedBox(height: 12),
                    
                    ...order.items.values.where((item) => item != null).map((item) => 
                      _buildOrderItem(item!, hasMultipleStores)
                    ).toList(),
                    
                    const SizedBox(height: 16),
                    
                    // Total
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: secondaryRed.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _tr('order.total', 'الإجمالي'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: black,
                            ),
                          ),
                          Text(
                            '${order.totalPrice.toStringAsFixed(2)} ${_tr('currency.dh', 'د.م')}',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: secondaryRed,
                            ),
                          ),
                        ],
                      ),
                    ),
                    
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOrderItem(ClientOrderItem item, bool hasMultipleStores) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: lightGrey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Main Item Row
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: greyBg,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: CustomNetworkImage(
                    imageUrl: item.productImage,
                    width: 50,
                    height: 50,
                    fit: BoxFit.cover,
                    placeholder: 'default',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: black,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.quantity}x • ${item.unitPrice.toStringAsFixed(2)} ${_tr('currency.dh', 'د.م')}',
                      style: TextStyle(
                        fontSize: 12,
                        color: greyText,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${item.subtotal.toStringAsFixed(2)} ${_tr('currency.dh', 'د.م')}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: black,
                ),
              ),
            ],
          ),
          
          // Store name if multiple stores
          if (item.businessName.isNotEmpty && hasMultipleStores)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.storefront_rounded,
                    size: 12,
                    color: secondaryRed,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    item.businessName,
                    style: TextStyle(
                      fontSize: 11,
                      color: secondaryRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          
          // Extras Section
          if (item.extras != null && item.extras!.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: greyBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.add_circle_outline_rounded,
                        size: 14,
                        color: greyText,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _tr('order.extras', 'الإضافات'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: greyText,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...item.extras!.values.where((extra) => extra != null).map((extra) => 
                    _buildOrderExtra(extra!)
                  ).toList(),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOrderExtra(ClientOrderExtra extra) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: secondaryRed.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Text(
                '+',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: secondaryRed,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  extra.productName,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: black,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${extra.quantity}x',
                  style: TextStyle(
                    fontSize: 11,
                    color: greyText,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '+${extra.subtotal.toStringAsFixed(2)} ${_tr('currency.dh', 'د.م')}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: secondaryRed,
            ),
          ),
        ],
      ),
    );
  }

  // Helper methods
  IconData _getStatusIcon(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return Icons.access_time_rounded;
      case OrderStatus.accepted:
        return Icons.check_circle_rounded;
      case OrderStatus.delivered:
        return Icons.local_shipping_rounded;
      case OrderStatus.cancelled:
        return Icons.cancel_rounded;
    }
  }

  Color _getStatusColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return Colors.orange;
      case OrderStatus.accepted:
        return Colors.green;
      case OrderStatus.delivered:
        return secondaryRed;
      case OrderStatus.cancelled:
        return greyText;
    }
  }

  String _getStatusText(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return _tr('order_status.pending', 'قيد الانتظار').toUpperCase();
      case OrderStatus.accepted:
        return _tr('order_status.accepted', 'مقبول').toUpperCase();
      case OrderStatus.delivered:
        return _tr('order_status.delivered', 'تم التوصيل').toUpperCase();
      case OrderStatus.cancelled:
        return _tr('order_status.cancelled', 'ملغي').toUpperCase();
    }
  }

  String _formatDetailedTime(DateTime dateTime) {
    final day = dateTime.day.toString().padLeft(2, '0');
    final month = dateTime.month.toString().padLeft(2, '0');
    final year = dateTime.year;
    final hour = dateTime.hour.toString().padLeft(2, '0');
    final minute = dateTime.minute.toString().padLeft(2, '0');
    
    return '$day/$month/$year • $hour:$minute';
  }
}