// widgets/checkout/order_confirmation_full_page.dart
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

class OrderConfirmationFullPage extends StatelessWidget {
  final Map<String, dynamic> orderData;
  final String deliveryOption;
  final String? selectedDeliveryMan;
  final double total;
  final int itemCount;
  final String? notes; // ✅ NEW: Added notes parameter

  const OrderConfirmationFullPage({
    super.key,
    required this.orderData,
    required this.deliveryOption,
    required this.selectedDeliveryMan,
    required this.total,
    required this.itemCount,
    this.notes, // ✅ NEW: Optional notes parameter
  });

  @override
  Widget build(BuildContext context) {
    final address = orderData['address'] ?? 'order_confirmation.default_address'.tr();
    final status = orderData['status'] ?? 'pending';
    final items = orderData['items'] as List<dynamic>? ?? [];
    final realItemCount = orderData['item_count'] ?? items.length;
    final orderId = orderData['order_id'] ?? 'unknown';
 
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              // Header with back button
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back, color: Colors.black87),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'order_confirmation.title'.tr(),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              
              // Success Animation Container
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.green.shade50,
                      Colors.green.shade100,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.green.withOpacity(0.2),
                      blurRadius: 20,
                      spreadRadius: 5,
                    ),
                  ],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: Colors.green.withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Colors.green,
                      size: 60,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              
              // Title with gradient
              ShaderMask(
                shaderCallback: (bounds) => LinearGradient(
                  colors: [Colors.green.shade600, Colors.green.shade400],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ).createShader(bounds),
                child: Text(
                  'order_confirmation.success_title'.tr(),
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              
              // Subtitle
              Text(
                'order_confirmation.success_message'.tr(),
                style: TextStyle(
                  color: Colors.grey[600],
                  fontSize: 16,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              
              // Order Details Card with shadow
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.grey.shade200, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.grey.withOpacity(0.1),
                      blurRadius: 25,
                      spreadRadius: 5,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Card Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.receipt_long,
                            color: Colors.green.shade600,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'order_confirmation.order_details'.tr(),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    
                    // Order Info Grid
                    _buildOrderInfoRow(
                      icon: Icons.tag,
                      label: 'order_confirmation.order_id'.tr(),
                      value: '#$orderId',
                      color: Colors.blue,
                    ),
                    _buildOrderInfoRow(
                      icon: Icons.circle,
                      label: 'order_confirmation.status'.tr(),
                      value: _getStatusText(status),
                      color: _getStatusColor(status),
                    ),
                    _buildOrderInfoRow(
                      icon: Icons.location_on,
                      label: 'order_confirmation.address'.tr(),
                      value: address,
                      color: Colors.red,
                    ),
                    _buildOrderInfoRow(
                      icon: Icons.delivery_dining,
                      label: 'order_confirmation.delivery_option'.tr(),
                      value: deliveryOption == 'all' 
                          ? 'order_confirmation.all_partners'.tr()
                          : 'order_confirmation.selected_partner'.tr(),
                      color: Colors.orange,
                    ),
                    if (deliveryOption == 'choose' && selectedDeliveryMan != null)
                      _buildOrderInfoRow(
                        icon: Icons.person,
                        label: 'order_confirmation.delivery_partner'.tr(),
                        value: selectedDeliveryMan!,
                        color: Colors.purple,
                      ),
           
                    _buildOrderInfoRow(
                      icon: Icons.attach_money,
                      label: 'order_confirmation.total_amount'.tr(),
                      value: '${total.toStringAsFixed(2)} ${'common.currency'.tr()}',
                      color: Colors.green,
                    ),
                    _buildOrderInfoRow(
                      icon: Icons.shopping_bag,
                      label: 'order_confirmation.items_count'.tr(),
                      value: '$realItemCount ${'common.products'.tr()}',
                      color: Colors.deepOrange,
                    ),
                    
                    // ✅ NEW: Display notes if available
                    if (notes != null && notes!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      _buildNotesSection(notes!),
                    ],
                    
                    // Show order items with extras
                    if (items.isNotEmpty) ...[
                      const SizedBox(height: 24),
                      const Divider(height: 1, thickness: 1),
                      const SizedBox(height: 20),
                      
                      // Items Header
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: Colors.deepOrange.shade50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.shopping_cart,
                              color: Colors.deepOrange.shade600,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'order_confirmation.order_items'.tr(),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      
                      // Items List
                      ...items.take(3).map((item) => _buildItemRow(item)).toList(),
                      
                      // Show more items indicator
                      if (items.length > 3)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade50,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Text(
                                'order_confirmation.more_items'.tr(args: [(items.length - 3).toString()]),
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.grey.shade600,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 36),
              
              // Action Buttons
              Row(
                children: [      
                  // Continue Button
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).popUntil((route) => route.isFirst);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC63232),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                        shadowColor: Colors.transparent,
                      ),
                      child: Text(
                        'order_confirmation.continue_shopping'.tr(),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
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

  // ✅ NEW: Build notes section
  Widget _buildNotesSection(String notesText) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.amber.shade200,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    Icons.edit_note_rounded,
                    color: Colors.amber.shade700,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'order_confirmation.additional_notes'.tr(),
                  style: TextStyle(
                    color: Colors.amber.shade900,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: Colors.amber.shade100,
                ),
              ),
              child: Text(
                notesText,
                style: const TextStyle(
                  fontSize: 14,
                  color: Colors.black87,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderInfoRow({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w500,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: Colors.black87,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemRow(Map<String, dynamic> item) {
    final productName = item['product_name'] ?? 'common.unknown_product'.tr();
    final quantity = item['quantity'] ?? 0;
    final price = (item['price'] ?? 0.0).toDouble();
    final businessName = item['business_name'] ?? 'common.unknown_store'.tr();
    final extras = item['extras'] as List<dynamic>? ?? [];
    final hasExtras = extras.isNotEmpty;
    final totalItemPrice = quantity * price;
    final extraTotal = extras.fold<double>(0, (sum, extra) {
      final extraQty = extra['quantity'] ?? 1;
      final extraPrice = (extra['unit_price'] ?? 0.0).toDouble();
      return sum + (extraQty * extraPrice);
    });
    final itemTotal = totalItemPrice + extraTotal;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Main item row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Quantity badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.deepOrange.shade50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.deepOrange.shade100),
                ),
                child: Text(
                  'x$quantity',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Colors.deepOrange.shade700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              
              // Product info
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      productName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${'common.from'.tr()} $businessName',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              
              // Price
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${totalItemPrice.toStringAsFixed(2)} ${'common.currency'.tr()}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  if (hasExtras)
                    Text(
                      '+${extraTotal.toStringAsFixed(2)} ${'common.currency'.tr()}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.green.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ],
          ),
          
          // Extras section
          if (hasExtras) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'order_confirmation.extras'.tr(),
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...extras.map((extra) {
                    final extraName = extra['product_name'] ?? 'common.extra'.tr();
                    final extraQuantity = extra['quantity'] ?? 1;
                    final extraPrice = (extra['unit_price'] ?? 0.0).toDouble();
                    
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: Colors.orange.shade400,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '$extraQuantity x $extraName',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.grey.shade700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Text(
                            '${(extraQuantity * extraPrice).toStringAsFixed(2)} ${'common.currency'.tr()}',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.green.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ],
              ),
            ),
          ],
          
          // Total for this item
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.green.shade100),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'order_confirmation.item_total'.tr(),
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.green.shade800,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                Text(
                  '${itemTotal.toStringAsFixed(2)} ${'common.currency'.tr()}',
                  style: TextStyle(
                    fontSize: 14,
                    color: Colors.green.shade800,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getStatusText(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return 'order_status.pending'.tr();
      case 'accepted':
        return 'order_status.accepted'.tr();
      case 'delivered':
        return 'order_status.delivered'.tr();
      case 'cancelled':
        return 'order_status.cancelled'.tr();
      default:
        return 'order_status.pending'.tr();
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.orange;
      case 'accepted':
        return Colors.blue;
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }
}