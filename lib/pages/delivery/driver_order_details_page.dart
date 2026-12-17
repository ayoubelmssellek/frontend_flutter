// pages/delivery/order_details_page.dart (Updated - Handles extras display)
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/providers/delivery_providers.dart';
import '../../models/order_model.dart';
import 'order_map_page.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/pages/orders/order_chat_page.dart';
import 'package:food_app/utils/gift_delivery_info.dart';
import 'package:food_app/utils/market_style.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/widgets/gift_delivery_banner.dart';
import 'package:food_app/utils/promo_pricing.dart';
import 'package:food_app/utils/whole_dirham.dart';

class OrderDetailsPage extends ConsumerStatefulWidget {
  final Order order;

  const OrderDetailsPage({super.key, required this.order});

  @override
  ConsumerState<OrderDetailsPage> createState() => _OrderDetailsPageState();
}

class _OrderDetailsPageState extends ConsumerState<OrderDetailsPage> {
  Order get order => widget.order;

  String _directionsBlockedMessageKey() {
    if (order.status == OrderStatus.delivered) {
      return 'order_details_page.delivered_no_directions';
    }
    return 'order_details_page.cancelled_no_directions';
  }

  String _tr(String key, String fallback) {
    final value = key.tr();
    return value == key ? fallback : value;
  }

  String _formatOfferTarget(OrderItem item) {
    final type = item.offerTargetType?.trim().toLowerCase();
    final localizedType = switch (type) {
      'category' => 'order.offer_target_category'.tr(),
      'listing' => 'order.offer_target_listing'.tr(),
      'owner' => 'order.offer_target_owner'.tr(),
      _ => item.offerTargetType ?? 'offer',
    };

    if (item.offerTargetName?.trim().isNotEmpty == true) {
      return '${item.offerTargetName!} ($localizedType)';
    }

    return localizedType;
  }

  Future<void> _callCustomer(BuildContext context) async {
    final String phoneNumber = order.clientPhone;
    final String cleanPhoneNumber = phoneNumber.replaceAll(
      RegExp(r'[^\d+]'),
      '',
    );

    String formattedPhoneNumber = cleanPhoneNumber;
    if (!cleanPhoneNumber.startsWith('+')) {
      if (cleanPhoneNumber.startsWith('0')) {
        formattedPhoneNumber = '+212${cleanPhoneNumber.substring(1)}';
      } else {
        formattedPhoneNumber = '+212$cleanPhoneNumber';
      }
    }

    final Uri phoneUri = Uri.parse('tel:$formattedPhoneNumber');

    try {
      final bool launched = await launchUrl(
        phoneUri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        if (context.mounted) {
          MessageHandler.showMessage(
            context,
            'order_details_page.could_not_open_phone',
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        MessageHandler.showMessage(
          context,
          'order_details_page.error_opening_phone',
        );
      }
    }
  }

  Future<void> _showCallDialog(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('order_details_page.call_customer'.tr()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('order_details_page.want_call_customer'.tr()),
            const SizedBox(height: 8),
            Text(
              'Phone: ${order.clientPhone}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.blue,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('common.cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: Text('order_details_page.call'.tr()),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await _callCustomer(context);
    }
  }

  void _openMaps(
    BuildContext context,
    String address,
    String title, {
    double? latitude,
    double? longitude,
    OrderMapDestinationKind destinationKind = OrderMapDestinationKind.customer,
  }) {
    final currentDriverId = ref.read(currentDeliveryManIdProvider);
    final effectiveDriverId = order.deliveryDriverId ?? currentDriverId;

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => OrderMapPage(
          address: address,
          title: title,
          latitude: latitude,
          longitude: longitude,
          orderId: order.id,
          driverId: effectiveDriverId,
          destinationKind: destinationKind,
        ),
      ),
    );
  }

  // Get coordinates for a business from order items
  ({double? lat, double? lng}) _getBusinessCoordinates(String businessName) {
    for (final item in order.itemsList) {
      if (item.businessName == businessName && item.hasBusinessCoordinates) {
        return (lat: item.businessLatitude, lng: item.businessLongitude);
      }
    }
    return (lat: null, lng: null);
  }

  // Get unique businesses from order items
  List<String> _getUniqueBusinesses() {
    final businesses = <String>{};
    for (final item in order.itemsList) {
      if (item.businessName.isNotEmpty) {
        businesses.add(item.businessName);
      }
    }
    return businesses.toList();
  }

  /// Real pickup places only — Uniqque Market is virtual (no store pin).
  bool _businessHasStorePlace(String businessName) {
    if (isUniqqueMarketStoreName(businessName)) return false;
    final coords = _getBusinessCoordinates(businessName);
    return coords.lat != null && coords.lng != null;
  }

  List<String> _getNavigableBusinesses() {
    return _getUniqueBusinesses().where(_businessHasStorePlace).toList();
  }

  // Show business selection then open in-app map
  Future<void> _showBusinessSelectionDialog(
    BuildContext context,
    String title,
  ) async {
    final businesses = _getNavigableBusinesses();

    if (businesses.isEmpty) {
      MessageHandler.showMessage(
        context,
        'order_details_page.no_store_location',
      );
      return;
    }

    if (businesses.length == 1) {
      final coords = _getBusinessCoordinates(businesses.first);
      _openMaps(
        context,
        businesses.first,
        title,
        latitude: coords.lat,
        longitude: coords.lng,
        destinationKind: OrderMapDestinationKind.store,
      );
      return;
    }

    // Multiple businesses — let driver pick one
    final selectedBusiness = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('order_details_page.select'.tr(namedArgs: {'item': title})),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: businesses.length,
            itemBuilder: (context, index) {
              final business = businesses[index];
              return ListTile(
                leading: const Icon(Icons.store),
                title: Text(business),
                onTap: () => Navigator.pop(context, business),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('common.cancel'.tr()),
          ),
        ],
      ),
    );

    if (selectedBusiness != null && context.mounted) {
      final coords = _getBusinessCoordinates(selectedBusiness);
      _openMaps(
        context,
        selectedBusiness,
        title,
        latitude: coords.lat,
        longitude: coords.lng,
        destinationKind: OrderMapDestinationKind.store,
      );
    }
  }

  void _showMapsDialog(BuildContext context, String address, String title) {
    _openMaps(
      context,
      address,
      title,
      latitude: order.latitude,
      longitude: order.longitude,
    );
  }

  // Build order item with extras displayed in compact format
  Widget _buildOrderItem(
    OrderItem item, {
    bool isPackChild = false,
    bool showBusinessBadge = true,
  }) {
    final hasExtras = item.extras != null && item.extras!.isNotEmpty;
    final imageUrl = _resolveImageUrl(item.productImage);
    final showChildPricing = !isPackChild;
    final hasUnitDiscount =
        item.baseUnitPrice > 0 && item.baseUnitPrice > item.finalUnitPrice;
    final hasLineDiscount = item.lineDiscountAmount > 0;
    final itemDiscountPercent = hasUnitDiscount
        ? (((item.baseUnitPrice - item.finalUnitPrice) / item.baseUnitPrice) *
                  100)
              .round()
        : 0;

    return Container(
      margin: EdgeInsets.only(bottom: isPackChild ? 6 : 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isPackChild ? Colors.white : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(8),
        border: isPackChild ? Border.all(color: Colors.amber.shade100) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(6),
                  color: Colors.grey.shade200,
                ),
                child: imageUrl.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Icon(
                              Icons.fastfood,
                              color: Colors.grey.shade400,
                            );
                          },
                        ),
                      )
                    : Icon(Icons.fastfood, color: Colors.grey.shade400),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (showChildPricing)
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (item.isVariablePrice) ...[
                            Text(
                              item.budgetHint.isNotEmpty
                                  ? item.budgetHint
                                  : formatOrderBudgetHint(
                                      isVariablePrice: true,
                                      budgetAmount: item.resolvedBudgetAmount,
                                    ),
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ] else ...[
                            if (item.quantityLabel.isNotEmpty)
                              Text(
                                item.quantityLabel,
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            Text(
                              '${item.unitPrice.mad} MAD',
                              style: TextStyle(
                                color: Colors.grey.shade700,
                                fontSize: 13,
                              ),
                            ),
                            if (hasUnitDiscount)
                              Text(
                                '${item.baseUnitPrice.mad} MAD',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey.shade500,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                          ],
                        ],
                      )
                    else
                      Text(
                        item.quantityLabel.isNotEmpty
                            ? '${item.quantityLabel} • ${'order_details_page.included_in_pack'.tr()}'
                            : 'order_details_page.included_in_pack'.tr(),
                        style: TextStyle(
                          color: Colors.grey.shade600,
                          fontSize: 13,
                        ),
                      ),
                    if (showBusinessBadge && item.businessName.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.blue.shade100),
                        ),
                        child: Text(
                          item.businessName,
                          style: const TextStyle(
                            color: Colors.blue,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (showChildPricing)
                Flexible(
                  fit: FlexFit.loose,
                  child: Text(
                    '${item.price.mad} MAD',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.black87,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
            ],
          ),
          if (showChildPricing && hasLineDiscount) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Row(
                children: [
                  Icon(Icons.local_offer, size: 16, color: Colors.red.shade600),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _tr('order.offer_applied', 'Offer Applied'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.red.shade700,
                          ),
                        ),
                        if ((item.offerTargetName?.trim().isNotEmpty ??
                                false) ||
                            (item.offerTargetType?.trim().isNotEmpty ?? false))
                          Text(
                            _formatOfferTarget(item),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.red.shade600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '-${item.lineDiscountAmount.mad} MAD',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade700,
                    ),
                  ),
                  if (itemDiscountPercent > 0) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        '-$itemDiscountPercent%',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade700,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (showChildPricing && hasExtras) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Icon(
                    Icons.add_circle_outline,
                    size: 16,
                    color: Colors.green.shade700,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'order_details_page.extras'.tr(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.green.shade800,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green.shade100,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    '${item.extras!.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.green.shade700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.green.shade100),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: item.extras!.values
                    .map(
                      (extra) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: BoxDecoration(
                                color: Colors.green.shade600,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${extra.quantity}x ${extra.productName}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Builder(
                              builder: (context) {
                                final hasDiscount =
                                    extra.baseUnitPrice > 0 &&
                                    extra.baseUnitPrice > extra.finalUnitPrice;
                                final baseTotal =
                                    extra.baseUnitPrice * extra.quantity;
                                final extraDiscountPercent = hasDiscount
                                    ? (((extra.baseUnitPrice -
                                                      extra.finalUnitPrice) /
                                                  extra.baseUnitPrice) *
                                              100)
                                          .round()
                                    : 0;

                                return Flexible(
                                  fit: FlexFit.loose,
                                  child: Wrap(
                                    alignment: WrapAlignment.end,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 4,
                                    runSpacing: 2,
                                    children: [
                                      Text(
                                        '+${extra.price.mad} MAD',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.green.shade700,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        textAlign: TextAlign.right,
                                      ),
                                      if (hasDiscount)
                                        Text(
                                          '+${baseTotal.mad} MAD',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.grey.shade500,
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                          textAlign: TextAlign.right,
                                        ),
                                      if (extraDiscountPercent > 0)
                                        Text(
                                          '(-$extraDiscountPercent%)',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Colors.green.shade700,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _tr('order_details_page.extras_total', 'Extras Total:'),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: Colors.grey.shade700,
                  ),
                ),
                Text(
                  '+${_calculateExtrasTotal(item.extras!).mad} MAD',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.green.shade700,
                  ),
                ),
              ],
            ),
          ],
          if (showChildPricing && (hasExtras || hasLineDiscount)) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primaryDisabled.withOpacity(0.35),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppColors.primaryDisabled),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'order_details_page.item_subtotal'.tr(),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryActive,
                    ),
                  ),
                  Text(
                    '${item.subtotal.mad} MAD',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryActive,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  double _calculateExtrasTotal(Map<String, OrderExtra> extras) {
    double total = 0.0;
    extras.forEach((key, extra) {
      total += extra.price;
    });
    return total;
  }

  String _resolveStoreName(String businessName) {
    final normalized = businessName.trim();
    return normalized.isEmpty ? 'Store' : normalized;
  }

  String _resolveImageUrl(String? rawPath) {
    if (rawPath == null || rawPath.trim().isEmpty) {
      return '';
    }

    final normalized = rawPath.replaceAll('\\/', '/').trim();
    final fullUrl = ImageHelper.getImageUrl(normalized);
    return Uri.encodeFull(fullUrl);
  }

  Widget _buildStoreSectionCard({
    required String storeName,
    required String storeLogoUrl,
    required List<Widget> children,
    required double subtotal,
    double promoOff = 0,
    String? promoCode,
  }) {
    final resolvedLogoUrl = _resolveImageUrl(storeLogoUrl);
    final off = promoOff > subtotal ? subtotal : promoOff;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE0E0E0), width: 1.2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: resolvedLogoUrl.isNotEmpty
                      ? Image.network(
                          resolvedLogoUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return const Icon(
                              Icons.storefront_rounded,
                              size: 18,
                              color: AppColors.primary,
                            );
                          },
                        )
                      : const Icon(
                          Icons.storefront_rounded,
                          size: 18,
                          color: AppColors.primary,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  storeName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'order_details_page.store_information'.tr(),
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.grey,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${subtotal.mad} MAD',
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
          if (off > 0)
            StorePayPanel(products: subtotal, off: off, code: promoCode),
        ],
      ),
    );
  }

  List<Widget> _buildOrderItemsWithPacks() {
    final standalone = <OrderItem>[];
    final groupedByPack = <String, List<OrderItem>>{};
    final packParents = <String, OrderItem>{};
    final packOrder = <String>[];
    final storeChildren = <String, List<Widget>>{};
    final storeTotals = <String, double>{};
    final storeLogos = <String, String>{};

    void addStoreEntry({
      required String storeName,
      required String storeLogo,
      required Widget child,
      required double subtotal,
    }) {
      storeChildren.putIfAbsent(storeName, () => <Widget>[]).add(child);
      storeTotals[storeName] = (storeTotals[storeName] ?? 0) + subtotal;
      if ((storeLogos[storeName] ?? '').isEmpty &&
          storeLogo.trim().isNotEmpty) {
        storeLogos[storeName] = storeLogo;
      }
    }

    for (final item in order.itemsList) {
      if (!item.isPackItem) {
        standalone.add(item);
        continue;
      }

      final key = item.packGroupKey;
      if (!groupedByPack.containsKey(key)) {
        groupedByPack[key] = <OrderItem>[];
        packOrder.add(key);
      }
      if (item.sourceType == 'pack') {
        packParents[key] = item;
      } else {
        groupedByPack[key]!.add(item);
      }
    }

    for (final key in packOrder) {
      final packItems = groupedByPack[key] ?? const <OrderItem>[];
      final packParent = packParents[key];
      if (packParent == null) {
        continue;
      }

      addStoreEntry(
        storeName: _resolveStoreName(packParent.businessName),
        storeLogo: packParent.businessLogo,
        subtotal: packParent.subtotal,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.amber.shade50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.amber.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.inventory_2,
                    size: 16,
                    color: Colors.amber.shade800,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${'order_details_page.pack_label'.tr()}: ${packParent.packDisplayName}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.amber.shade900,
                      ),
                    ),
                  ),
                  Text(
                    'order_details_page.pack_items_count'.tr(
                      namedArgs: {'count': packItems.length.toString()},
                    ),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.amber.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildOrderItem(packParent, showBusinessBadge: false),
              if (packItems.isNotEmpty) const SizedBox(height: 6),
              if (packItems.isNotEmpty)
                Text(
                  'order_details_page.included_products'.tr(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700,
                  ),
                ),
              if (packItems.isNotEmpty) const SizedBox(height: 6),
              ...packItems.map(
                (item) => _buildOrderItem(
                  item,
                  isPackChild: true,
                  showBusinessBadge: false,
                ),
              ),
            ],
          ),
        ),
      );
    }

    for (final item in standalone) {
      addStoreEntry(
        storeName: _resolveStoreName(item.businessName),
        storeLogo: item.businessLogo,
        subtotal: item.subtotal,
        child: _buildOrderItem(item, showBusinessBadge: false),
      );
    }

    return storeChildren.entries
        .map(
          (entry) => _buildStoreSectionCard(
            storeName: entry.key,
            storeLogoUrl: storeLogos[entry.key] ?? '',
            children: entry.value,
            subtotal: storeTotals[entry.key] ?? 0,
            promoOff: promoOffForStore(
              storeName: entry.key,
              promoScope: order.promoScope,
              promoStoreName: order.promoStoreName,
              promoDiscount: order.promoDiscount,
            ),
            promoCode: order.promoCode,
          ),
        )
        .toList();
  }

  // Calculate order subtotal (items + extras)
  double get _orderSubtotal {
    double subtotal = 0.0;
    for (final item in order.itemsList) {
      subtotal += item.subtotal;
    }
    return subtotal;
  }

  @override
  Widget build(BuildContext context) {
    final uniqueBusinesses = _getUniqueBusinesses();
    final navigableBusinesses = _getNavigableBusinesses();
    final isDirectionsBlocked =
        order.status == OrderStatus.cancelled ||
        order.status == OrderStatus.delivered;
    final totalExtrasCount = order.itemsList.fold(
      0,
      (sum, item) => item.sourceType == 'pack_item'
          ? sum
          : sum + (item.extras?.length ?? 0),
    );

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppChrome.bar(
        title: Text(
          'order_details_page.order'.tr(
            namedArgs: {'id': order.displayId.toString()},
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeaderCard(),
            const SizedBox(height: 14),

            // Order Summary
            _buildSection(
              title: 'order_details_page.order_summary'.tr(),
              icon: Icons.receipt,
              children: [
                _buildInfoRow(
                  'order_details_page.order_id'.tr(),
                  order.displayId.toString(),
                ),
                _buildInfoRow(
                  'order_details_page.total_amount'.tr(),
                  '${order.totalPrice.mad} MAD',
                ),
                _buildInfoRow(
                  'order_details_page.status'.tr(),
                  _getStatusText(order.status),
                ),
                _buildInfoRow(
                  'order_details_page.items_count'.tr(),
                  order.itemCount.toString(),
                ),
                if (totalExtrasCount > 0)
                  _buildInfoRow(
                    'order_details_page.extras_count'.tr(),
                    'order_details_page.extras_count_value'.tr(
                      namedArgs: {'count': totalExtrasCount.toString()},
                    ),
                  ),
                _buildInfoRow(
                  'order_details_page.stores'.tr(),
                  uniqueBusinesses.length.toString(),
                ),
                if (order.createdAt != null)
                  _buildInfoRow(
                    'order_details_page.created'.tr(),
                    _formatDate(order.createdAt!),
                  ),
                if (order.acceptedDate != null)
                  _buildInfoRow(
                    'order_details_page.accepted_date'.tr(),
                    _formatDate(order.acceptedDate!),
                  ),

                // Additional Notes (if available)
                if (order.hasNotes) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryDisabled.withOpacity(0.35),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.primaryDisabled),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.note,
                              size: 16,
                              color: AppColors.primaryActive,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'order_details_page.additional_notes'.tr(),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryActive,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          order.notes!,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),

            // Delivery Information
            Builder(
              builder: (_) {
                  final gift = GiftDeliveryInfo.fromPayload(
                    isGift: order.isGift,
                    recipientName: order.recipientName,
                    recipientPhone: order.recipientPhone,
                    locationNotes: order.locationNotes,
                    senderName: order.clientName,
                    recipientAddress: order.address,
                  );
                  if (!gift.isGift) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: GiftDeliveryBanner(
                      info: gift,
                    ),
                  );
              },
            ),
            _buildSection(
              title: 'order_details_page.delivery_information'.tr(),
              icon: Icons.location_on,
              children: [
                ...() {
                  final label = order.locationName?.trim();
                  final floor = order.floor?.trim();
                  final building = order.buildingName?.trim();
                  final gift = GiftDeliveryInfo.fromPayload(
                    isGift: order.isGift,
                    recipientName: order.recipientName,
                    recipientPhone: order.recipientPhone,
                    locationNotes: order.locationNotes,
                    senderName: order.clientName,
                  );
                  final notes = gift.addressNotes?.trim();

                  return <Widget>[
                    _buildInfoRow(
                      'order_details_page.delivery_address'.tr(),
                      order.address,
                    ),
                    if (label != null && label.isNotEmpty)
                      _buildInfoRow(
                        _tr('address_details.label', 'Address Label'),
                        label,
                      ),
                    if (floor != null)
                      _buildInfoRow(
                        _tr('address_details.apartment', 'Floor / Apartment'),
                        floor,
                      ),
                    if (building != null)
                      _buildInfoRow(
                        _tr('address_details.building', 'Building Name'),
                        building,
                      ),
                    if (notes != null)
                      _buildInfoRow(
                        _tr('address_details.notes', 'Additional Notes'),
                        notes,
                      ),

                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          if (isDirectionsBlocked) {
                            MessageHandler.showMessage(
                              context,
                              _directionsBlockedMessageKey(),
                            );
                            return;
                          }
                          _openMaps(
                            context,
                            order.address,
                            'Delivery',
                            latitude: order.latitude,
                            longitude: order.longitude,
                          );
                        },
                        icon: const Icon(Icons.map, size: 18),
                        label: Text(
                          'order_details_page.open_delivery_location'.tr(),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ];
                }(),
              ],
            ),
            const SizedBox(height: 14),

            // Store Information
            _buildSection(
              title: 'order_details_page.store_information'.tr(),
              icon: Icons.store,
              children: [
                if (uniqueBusinesses.isNotEmpty) ...[
                  _buildInfoRow(
                    'order_details_page.number_of_stores'.tr(),
                    uniqueBusinesses.length.toString(),
                  ),
                  const SizedBox(height: 8),
                  ...uniqueBusinesses.asMap().entries.map((entry) {
                    final index = entry.key;
                    final business = entry.value;
                    return Padding(
                      padding: EdgeInsets.only(bottom: 8, left: 8),
                      child: Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Center(
                              child: Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              business,
                              style: const TextStyle(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                  const SizedBox(height: 8),

                  if (navigableBusinesses.isNotEmpty)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () {
                          if (isDirectionsBlocked) {
                            MessageHandler.showMessage(
                              context,
                              _directionsBlockedMessageKey(),
                            );
                            return;
                          }
                          _showBusinessSelectionDialog(context, 'Store');
                        },
                        icon: const Icon(Icons.directions, size: 18),
                        label: Text(
                          navigableBusinesses.length == 1
                              ? 'order_details_page.directions_to_store'.tr()
                              : 'order_details_page.select_store_for_directions'
                                    .tr(),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.primary,
                          elevation: 0,
                          side: const BorderSide(color: AppColors.primary),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    )
                  else
                    Text(
                      'order_details_page.no_store_location'.tr(),
                      style: const TextStyle(
                        color: Colors.grey,
                        fontStyle: FontStyle.italic,
                        height: 1.35,
                      ),
                    ),
                ] else ...[
                  Text(
                    'order_details_page.no_store_information'.tr(),
                    style: const TextStyle(
                      color: Colors.grey,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),

            // Order Items with Extras
            _buildSection(
              title: 'order_details_page.order_items'.tr(
                namedArgs: {
                  'count': order.itemCount.toString(),
                  'extras': totalExtrasCount > 0
                      ? ' + $totalExtrasCount ${totalExtrasCount == 1 ? "extra" : "extras"}'
                      : '',
                },
              ),
              icon: Icons.shopping_bag,
              children: [
                // Items List
                ..._buildOrderItemsWithPacks(),

                const Divider(),

                // Order Totals Breakdown
                Builder(
                  builder: (context) {
                    final promoLines = PromoPriceLines.of(
                      subtotal: order.subtotalPrice,
                      discountAmount: order.discountAmount,
                      promoDiscount: order.promoDiscount,
                      promoScope: order.promoScope,
                      promoStoreName: order.promoStoreName,
                    );
                    return Column(
                  children: [
                    // Subtotal
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            promoLines.discount > 0
                                ? 'order_details_page.subtotal_before_discount'
                                      .tr()
                                : 'order_details_page.subtotal'.tr(),
                          ),
                          Text('${promoLines.subtotal.mad} MAD'),
                        ],
                      ),
                    ),

                    // Delivery Fee
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('order_details_page.delivery_fee'.tr()),
                          Text('${order.deliveryFee.mad} MAD'),
                        ],
                      ),
                    ),

                    // Service Fee (same as checkout step 2)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('order_details_page.service_fee'.tr()),
                          Text('${order.serviceFee.mad} MAD'),
                        ],
                      ),
                    ),

                    // Collect fee (non-priced / budget products)
                    if (order.collectFee > 0.009)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('order_details_page.collect_fee'.tr()),
                            Text('${order.collectFee.mad} MAD'),
                          ],
                        ),
                      ),

                    // Discount (if any)
                    if (promoLines.discount > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'order_details_page.discount'.tr(),
                              style: const TextStyle(color: Colors.green),
                            ),
                            Text(
                              '-${promoLines.discount.mad} MAD',
                              style: const TextStyle(color: Colors.green),
                            ),
                          ],
                        ),
                      ),

                    // Promo Code (if used)
                    if (order.promoCode != null && order.promoCode!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'order_details_page.promo_code'.tr(),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.green,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.green.shade200,
                                ),
                              ),
                              child: Text(
                                promoLines.appliesTo.isEmpty
                                    ? order.promoCode!.trim()
                                    : '${order.promoCode!.trim()} · ${promoLines.appliesTo}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.green,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                    const Divider(height: 12),

                    // Total Amount
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'order_details_page.total_amount_label'.tr(),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            '${order.totalPrice.mad} MAD',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Customer Information
            _buildSection(
              title: 'order_details_page.customer_information'.tr(),
              icon: Icons.person,
              children: [
                _buildInfoRow(
                  'order_details_page.name'.tr(),
                  order.customerName,
                ),
                if (order.status == OrderStatus.accepted ||
                    order.status == OrderStatus.delivered) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => OrderChatPage(
                                  orderId: order.id,
                                  isDriver: true,
                                  peerName: order.customerName,
                                  orderLabel: 'order_details_page.order'.tr(
                                    namedArgs: {
                                      'id': order.displayId.toString(),
                                    },
                                  ),
                                  allowSend:
                                      ChatInboxRules.driverOrderInInbox(order),
                                  openedAt: order.createdAt,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.chat_bubble_outline, size: 18),
                          label: Text(
                            _tr('order_details_page.chat_customer', 'Chat'),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF25A565),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _showCallDialog(context),
                        icon: const Icon(Icons.phone, size: 18),
                        label: Text(
                          order.isGift
                              ? _tr(
                                  'order_details_page.call_sender',
                                  'Call sender',
                                )
                              : 'order_details_page.call_customer'.tr(),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                    if (order.isGift &&
                        (order.recipientPhone?.trim().isNotEmpty ??
                            false)) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () => _showCallRecipientDialog(context),
                          icon: const Icon(Icons.phone_forwarded, size: 18),
                          label: Text(
                            _tr(
                              'order_details_page.call_recipient',
                              'Call recipient',
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _callPhone(BuildContext context, String phoneNumber) async {
    final cleanPhoneNumber = phoneNumber.replaceAll(RegExp(r'[^\d+]'), '');
    var formattedPhoneNumber = cleanPhoneNumber;
    if (!cleanPhoneNumber.startsWith('+')) {
      if (cleanPhoneNumber.startsWith('0')) {
        formattedPhoneNumber = '+212${cleanPhoneNumber.substring(1)}';
      } else {
        formattedPhoneNumber = '+212$cleanPhoneNumber';
      }
    }
    final phoneUri = Uri.parse('tel:$formattedPhoneNumber');
    try {
      final launched = await launchUrl(
        phoneUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        MessageHandler.showMessage(
          context,
          'order_details_page.could_not_open_phone',
        );
      }
    } catch (_) {
      if (context.mounted) {
        MessageHandler.showMessage(
          context,
          'order_details_page.error_opening_phone',
        );
      }
    }
  }

  Future<void> _showCallRecipientDialog(BuildContext context) async {
    final phone = order.recipientPhone?.trim() ?? '';
    if (phone.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          _tr('order_details_page.call_recipient', 'Call recipient'),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _tr(
                'order_details_page.want_call_recipient',
                'Call the recipient?',
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${order.recipientName?.trim().isNotEmpty == true ? order.recipientName!.trim() : _tr('gift_delivery.someone_else', 'Someone else')}\n$phone',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.blue,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('common.cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              foregroundColor: Colors.white,
            ),
            child: Text('order_details_page.call'.tr()),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await _callPhone(context, phone);
    }
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year} ${date.hour}:${date.minute.toString().padLeft(2, '0')}';
  }

  Widget _buildHeaderCard() {
    final statusColor = _getStatusColor(order.status);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF7A2F), Color(0xFFFF5A1F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'order_details_page.order'.tr(
              namedArgs: {'id': order.displayId.toString()},
            ),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _getStatusText(order.status),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${order.totalPrice.mad} MAD',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFECECEC)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: const Color(0x1AFF5A1F),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 18, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 128,
            child: Text(
              '$label:',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Color(0xFF555555),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                height: 1.35,
                color: Color(0xFF1F1F1F),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return AppColors.primary;
      case OrderStatus.accepted:
        return Colors.blue;
      case OrderStatus.delivered:
        return Colors.green;
      case OrderStatus.cancelled:
        return Colors.red;
    }
  }

  String _getStatusText(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return 'order_details_page.status_pending'.tr();
      case OrderStatus.accepted:
        return 'order_details_page.status_accepted'.tr();
      case OrderStatus.delivered:
        return 'order_details_page.status_delivered'.tr();
      case OrderStatus.cancelled:
        return 'order_details_page.status_cancelled'.tr();
    }
  }
}
