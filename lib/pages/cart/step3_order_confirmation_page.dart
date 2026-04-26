// lib/pages/cart/step3_order_confirmation_page.dart
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class Step3OrderConfirmationPage extends StatelessWidget {
  final Map<String, dynamic> orderData;

  const Step3OrderConfirmationPage({super.key, required this.orderData});

  @override
  Widget build(BuildContext context) {
    final order = _extractOrder(orderData);
    final pricing = order['pricing'] is Map
        ? Map<String, dynamic>.from(order['pricing'] as Map)
        : const <String, dynamic>{};
    final items = _extractItems(order);
    final apiNotes = order['notes'];
    final apiDeliveryPartner =
        order['delivery_driver_name']?.toString() ?? 'N/A';
    final deliveryDisplay =
        apiDeliveryPartner.trim().isEmpty || apiDeliveryPartner == 'N/A'
        ? _tr('order_confirmation.sent_to_all_drivers', 'Sent to all drivers')
        : apiDeliveryPartner;
    final address =
        order['address']?.toString() ??
        _tr('order_confirmation.default_address', 'Address unavailable');
    final locationName = order['location_name']?.toString() ?? '';
    final buildingName = order['building_name']?.toString() ?? '';
    final floor = order['floor']?.toString() ?? '';
    final locationNotes = order['location_notes']?.toString() ?? '';
    final status = order['status']?.toString() ?? 'pending';
    final realItemCount = _parseInt(order['item_count']) ?? items.length;
    final orderId =
        order['order_id']?.toString() ?? order['id']?.toString() ?? 'unknown';
    final subtotalAmount =
      _parseDouble(pricing['subtotal_price'] ?? order['subtotal_price']) ??
      0.0;
    final discountAmount =
      _parseDouble(pricing['discount_amount'] ?? order['discount_amount']) ??
      0.0;
    final deliveryFee =
      _parseDouble(pricing['delivery_fee'] ?? order['delivery_fee']) ?? 0.0;
    final serviceFee =
      _parseDouble(pricing['service_fee'] ?? order['service_fee']) ?? 0.0;
    final totalAmount =
      _parseDouble(pricing['total_price'] ?? order['total_price']) ?? 0.0;
    final promoCode = (pricing['promo_code'] ?? order['promo_code'])
      ?.toString()
      .trim();

    return Scaffold(
      backgroundColor: const Color(0xFFF8F8F8),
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

              // Success Header Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.06),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_circle_rounded,
                        color: Colors.green,
                        size: 36,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'order_confirmation.success_title'.tr(),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_tr('order_confirmation.order_id', 'رقم الطلب')}: #$orderId',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _getStatusColor(status).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _getStatusText(status),
                        style: TextStyle(
                          color: _getStatusColor(status),
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Summary Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.receipt_long,
                            color: Colors.green.shade600,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _tr('order_confirmation.summary', 'ملخص الطلب'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildSummaryRow(
                      _tr('order_confirmation.total_amount', 'الإجمالي'),
                      '${totalAmount.toStringAsFixed(2)} ${'common.currency'.tr()}',
                    ),
                    if (subtotalAmount > 0)
                      _buildSummaryRow(
                        _tr('price_breakdown.subtotal', 'المجموع الفرعي'),
                        '${subtotalAmount.toStringAsFixed(2)} ${'common.currency'.tr()}',
                      ),
                    if (discountAmount > 0)
                      _buildSummaryRow(
                        _tr('price_breakdown.discount', 'الخصم'),
                        '-${discountAmount.toStringAsFixed(2)} ${'common.currency'.tr()}',
                      ),
                    if (deliveryFee > 0)
                      _buildSummaryRow(
                        _tr('price_breakdown.delivery', 'رسوم التوصيل'),
                        '${deliveryFee.toStringAsFixed(2)} ${'common.currency'.tr()}',
                      ),
                    if (serviceFee > 0)
                      _buildSummaryRow(
                        _tr('price_breakdown.service_fee', 'رسوم الخدمة'),
                        '${serviceFee.toStringAsFixed(2)} ${'common.currency'.tr()}',
                      ),
                    if (promoCode != null && promoCode.isNotEmpty)
                      _buildSummaryRow(
                        _tr('checkout.promo_code', 'Promo code'),
                        promoCode,
                      ),
                    _buildSummaryRow(
                      _tr('order_confirmation.items_count', 'عدد المنتجات'),
                      '$realItemCount ${'common.products'.tr()}',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Address Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.red.shade50,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.location_on,
                        color: Colors.red.shade400,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _tr('order_confirmation.address', 'عنوان التوصيل'),
                            style: TextStyle(
                              color: Colors.grey.shade700,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            address.toString(),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                          if (locationName.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${_tr('order_confirmation.location_name', 'Location')}: $locationName',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade700,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          if (buildingName.isNotEmpty || floor.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${_tr('order_confirmation.building', 'Building')}: ${buildingName.isNotEmpty ? buildingName : '-'}${floor.isNotEmpty ? '  •  ${_tr('order_confirmation.floor', 'Floor')}: $floor' : ''}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade700,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                          if (locationNotes.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              '${_tr('order_confirmation.location_notes', 'Notes')}: $locationNotes',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade700,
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
              const SizedBox(height: 16),

              // Delivery Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.delivery_dining,
                            color: Colors.orange.shade600,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _tr('order_confirmation.delivery_partner', 'الموصل'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _buildSummaryRow(
                      _tr('order_confirmation.delivery_partner', 'الموصل'),
                      deliveryDisplay,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Items Card
              if (items.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.05),
                        blurRadius: 14,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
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
                          const SizedBox(width: 10),
                          Text(
                            'order_confirmation.order_items'.tr(),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: Colors.black87,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ...items
                          .map(
                            (item) => _isPackItem(item)
                                ? _buildPackRow(item)
                                : _buildItemRow(item),
                          )
                          .toList(),
                    ],
                  ),
                ),

              if (apiNotes != null &&
                  apiNotes.toString().trim().isNotEmpty) ...[
                const SizedBox(height: 16),
                _buildNotesSection(apiNotes.toString()),
              ],

              const SizedBox(height: 28),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(
                          context,
                        ).popUntil((route) => route.isFirst);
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

  Widget _buildNotesSection(String notesText) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.amber.shade200, width: 1),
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
                border: Border.all(color: Colors.amber.shade100),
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

  Widget _buildSummaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemRow(Map<String, dynamic> item) {
    final productName =
        item['product_name'] ??
        item['name'] ??
        item['product'] ??
        'common.unknown_product'.tr();
    final quantity = _parseInt(item['quantity'] ?? item['qty']) ?? 0;
    final unitPrice =
        _parseDouble(
          item['unit_price'] ?? item['product_price'] ?? item['price'],
        ) ??
        0.0;
    final businessName =
        item['business_name'] ??
        item['store_name'] ??
        item['business'] ??
        'common.unknown_store'.tr();
    final extras = _asList(
      item['extras'] ?? item['selected_extras'] ?? item['options'],
    );
    final hasExtras = extras.isNotEmpty;
    // In this API, item.price is the main product total (without extras).
    final productTotal =
        _parseDouble(item['price'] ?? item['product_total']) ??
        (quantity * unitPrice);
    final extraTotal = extras.fold<double>(0, (sum, extra) {
      final extraQty = extra['quantity'] ?? extra['qty'] ?? 1;
      final extraPrice =
          _parseDouble(
            extra['price'] ?? extra['unit_price'] ?? extra['product_price'],
          ) ??
          0.0;
      // In this API, extra.price is the extra total (already quantity-based).
      final extraTotal =
          _parseDouble(extra['price'] ?? extra['total']) ??
          (extraQty * extraPrice);
      return sum + extraTotal;
    });
    final itemTotal = productTotal + extraTotal;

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
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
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
                    '${productTotal.toStringAsFixed(2)} ${'common.currency'.tr()}',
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
                    final extraName =
                        extra['product_name'] ??
                        extra['name'] ??
                        'common.extra'.tr();
                    final extraQuantity =
                        extra['quantity'] ?? extra['qty'] ?? 1;
                    final extraPrice =
                        _parseDouble(
                          extra['unit_price'] ??
                              extra['price'] ??
                              extra['product_price'],
                        ) ??
                        0.0;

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

  bool _isPackItem(Map<String, dynamic> item) {
    if (item['source_type']?.toString().toLowerCase() == 'pack') return true;
    if (item.containsKey('pack_name')) return true;
    if (item['items'] is List && item['product_name'] == null) return true;
    return false;
  }

  Widget _buildPackRow(Map<String, dynamic> pack) {
    final packName =
        pack['pack_name']?.toString() ?? _tr('common.packs', 'Pack');
    final businessName =
        pack['business_name']?.toString() ?? 'common.unknown_store'.tr();
    final quantity = _parseInt(pack['quantity']) ?? 1;
    final rawItems = _asList(pack['items'])
        .map((item) => Map<String, dynamic>.from(item))
        .toList();

    final packTotal = rawItems.fold<double>(0, (sum, item) {
      final lineTotal =
          _parseDouble(item['price'] ?? item['line_total']) ??
          ((_parseInt(item['quantity']) ?? 1) *
              (_parseDouble(item['unit_price']) ?? 0));
      return sum + lineTotal;
    });

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFAF0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFE7C2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFC63232).withOpacity(0.08),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFC63232).withOpacity(0.2)),
                ),
                child: Text(
                  'x$quantity',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFC63232),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      packName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_tr('common.from', 'from')} $businessName',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${packTotal.toStringAsFixed(2)} ${'common.currency'.tr()}',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          if (rawItems.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...rawItems.map((item) {
              final name = item['product_name']?.toString() ?? _tr('common.item', 'Item');
              final qty = _parseInt(item['quantity']) ?? 1;
              final lineTotal =
                  _parseDouble(item['price'] ?? item['line_total']) ??
                  (qty * (_parseDouble(item['unit_price']) ?? 0));

              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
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
                        '$qty x $name',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${lineTotal.toStringAsFixed(2)} ${'common.currency'.tr()}',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ],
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

  Map<String, dynamic> _extractOrder(Map<String, dynamic> raw) {
    if (raw['data'] is Map) {
      final data = raw['data'] as Map;
      if (data['data'] is Map) {
        return Map<String, dynamic>.from(data['data'] as Map);
      }
      return Map<String, dynamic>.from(data);
    }
    if (raw['order'] is Map) {
      return Map<String, dynamic>.from(raw['order'] as Map);
    }
    if (raw['success'] == true && raw['data'] is Map) {
      return Map<String, dynamic>.from(raw['data'] as Map);
    }
    return raw;
  }

  List<Map<String, dynamic>> _extractItems(Map<String, dynamic> order) {
    final itemsRaw =
        order['items'] ?? order['products'] ?? order['order_items'];
    return _asList(
      itemsRaw,
    ).map((item) => Map<String, dynamic>.from(item)).toList();
  }

  List<dynamic> _asList(dynamic value) {
    if (value is List) return value;
    return [];
  }

  double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }
}
