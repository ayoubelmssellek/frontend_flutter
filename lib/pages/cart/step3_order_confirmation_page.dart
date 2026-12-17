// lib/pages/cart/step3_order_confirmation_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/promo_pricing.dart';
import 'package:food_app/utils/whole_dirham.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class Step3OrderConfirmationPage extends ConsumerStatefulWidget {
  final Map<String, dynamic> orderData;

  const Step3OrderConfirmationPage({super.key, required this.orderData});

  @override
  ConsumerState<Step3OrderConfirmationPage> createState() =>
      _Step3OrderConfirmationPageState();
}

class _Step3OrderConfirmationPageState
    extends ConsumerState<Step3OrderConfirmationPage> {
  bool _orderStateSynced = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncOrderState();
    });
  }

  Future<void> _syncOrderState() async {
    if (_orderStateSynced || !mounted) return;
    _orderStateSynced = true;

    final createdOrder = extractClientOrderFromCreateResponse(widget.orderData);
    if (createdOrder != null) {
      ref.read(clientOrdersProvider.notifier).upsertOrder(createdOrder);
      ref.read(activeClientOrdersProvider.notifier).upsertOrder(createdOrder);
    }

    final clientId = ref.read(clientIdProvider);
    if (clientId != 0) {
      await ref
          .read(clientOrdersProvider.notifier)
          .refreshClientOrders(clientId, caller: 'order_confirmation.init');
      await ref
          .read(activeClientOrdersProvider.notifier)
          .refreshActiveClientOrders(
            clientId,
            caller: 'order_confirmation.init',
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = _extractOrder(widget.orderData);
    final pricing = order['pricing'] is Map
        ? Map<String, dynamic>.from(order['pricing'] as Map)
        : const <String, dynamic>{};
    final items = _extractItems(order);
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
    final status = order['status']?.toString() ?? 'pending';
    final realItemCount = _countPurchasedItems(items);
    final orderId =
        order['order_id']?.toString() ?? order['id']?.toString() ?? 'unknown';
    final discountAmount =
        _parseDouble(pricing['discount_amount'] ?? order['discount_amount']) ??
        0.0;
    final totalAmount =
        _parseDouble(pricing['total_price'] ?? order['total_price']) ?? 0.0;
    final oldTotal = _parseDouble(
      pricing['old_total'] ??
          pricing['old_price'] ??
          order['old_total'] ??
          order['old_price'],
    );
    final subtotal = _parseDouble(
      pricing['subtotal_price'] ??
          pricing['subtotal'] ??
          order['subtotal_price'] ??
          order['subtotal'],
    );
    final deliveryFee = _parseDouble(
      pricing['delivery_fee'] ?? order['delivery_fee'],
    );
    final collectFee = _parseDouble(
      pricing['collect_fee'] ?? order['collect_fee'],
    );
    final serviceFee = _parseDouble(
      pricing['service_fee'] ?? order['service_fee'],
    );
    final discountPercent = _parseDouble(
      pricing['discount_percent'] ?? order['discount_percent'],
    );
    final promoCode = (pricing['promo_code'] ?? order['promo_code'])
        ?.toString()
        .trim();
    final promoLines = PromoPriceLines.of(
      subtotal: subtotal ?? 0,
      discountAmount: discountAmount,
      promoDiscount:
          _parseDouble(pricing['promo_discount'] ?? order['promo_discount']) ??
          0,
      promoScope: (pricing['promo_scope'] ?? order['promo_scope'])?.toString(),
      promoStoreName: (pricing['promo_store_name'] ?? order['promo_store_name'])
          ?.toString(),
    );
    final shownSubtotal = subtotal == null ? null : promoLines.subtotal;
    final shownDiscount = promoLines.discount;

    return Scaffold(
      backgroundColor: greyBg,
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

              // Enhanced Summary Card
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
                    if (oldTotal != null &&
                        oldTotal > 0 &&
                        oldTotal > totalAmount)
                      _buildSummaryRow(
                        _tr('price_breakdown.old_total', 'السعر قبل الخصم'),
                        '${oldTotal.mad} ${'common.currency'.tr()}',
                      ),
                    _buildSummaryRow(
                      _tr('order_confirmation.items_count', 'عدد المنتجات'),
                      '$realItemCount ${'common.products'.tr()}',
                    ),
                    if (shownSubtotal != null && shownSubtotal > 0)
                      _buildSummaryRow(
                        shownDiscount > 0
                            ? _tr(
                                'price_breakdown.subtotal_before_discount',
                                'Subtotal before discounts',
                              )
                            : _tr('price_breakdown.subtotal', 'المجموع الفرعي'),
                        '${shownSubtotal.mad} ${'common.currency'.tr()}',
                      ),
                    if (deliveryFee != null && deliveryFee > 0)
                      _buildSummaryRow(
                        _tr('price_breakdown.delivery_fee', 'رسوم التوصيل'),
                        '${deliveryFee.mad} ${'common.currency'.tr()}',
                      ),
                    if (serviceFee != null)
                      _buildSummaryRow(
                        _tr('price_breakdown.service_fee', 'رسوم الخدمة'),
                        '${serviceFee.mad} ${'common.currency'.tr()}',
                      ),
                    if (collectFee != null && collectFee > 0.009)
                      _buildSummaryRow(
                        _tr('price_breakdown.collect_fee', 'رسوم الشراء'),
                        '${collectFee.mad} ${'common.currency'.tr()}',
                      ),
                    if (shownDiscount > 0)
                      _buildSummaryRow(
                        _tr('price_breakdown.discount', 'Discount'),
                        '-${shownDiscount.mad} ${'common.currency'.tr()}',
                      ),
                    if (discountPercent != null && discountPercent > 0)
                      _buildSummaryRow(
                        _tr('price_breakdown.discount_percent', 'نسبة الخصم'),
                        '-${discountPercent.toStringAsFixed(0)}%',
                      ),
                    if (promoCode != null && promoCode.isNotEmpty)
                      _buildSummaryRow(
                        _tr('checkout.promo_code', 'Promo code'),
                        promoCode,
                      ),
                    if (promoLines.appliesTo.isNotEmpty)
                      _buildSummaryRow(
                        _tr('checkout.promo_applies_to', 'Applies to'),
                        promoLines.appliesTo,
                      ),
                    const SizedBox(height: 10),
                    // Total price prominently
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _tr('order_confirmation.total_amount', 'الإجمالي'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${totalAmount.mad} ${'common.currency'.tr()}',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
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
                            color: AppColors.primaryDisabled.withOpacity(0.35),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            Icons.delivery_dining,
                            color: AppColors.primary,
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

              const SizedBox(height: 20),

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
                        backgroundColor: AppColors.primary,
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

  int _countPurchasedItems(List<Map<String, dynamic>> items) {
    if (items.isEmpty) return 0;

    final purchased = items.where((item) {
      final sourceType = item['source_type']?.toString().toLowerCase().trim();
      return sourceType != 'pack_item';
    }).length;

    return purchased > 0 ? purchased : items.length;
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
        return AppColors.primary;
      case 'accepted':
        return Colors.blue;
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return AppColors.primary;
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
