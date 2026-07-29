import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/create_service_request_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'order_theme.dart';
import 'order_helpers.dart';
import 'order_card.dart';
import 'client_order_details_page.dart';

/// Active grocery orders + active service requests on the client home.
class OrdersSection extends ConsumerStatefulWidget {
  const OrdersSection({super.key});

  @override
  ConsumerState<OrdersSection> createState() => _OrdersSectionState();
}

class _ActiveFeedItem {
  const _ActiveFeedItem.order(this.order) : request = null;
  const _ActiveFeedItem.request(this.request) : order = null;

  final ClientOrder? order;
  final ServiceRequestModel? request;

  bool get isOrder => order != null;

  DateTime get sortAt {
    if (order != null) {
      final u = order!.updatedAt;
      final c = order!.createdAt;
      return u.isAfter(c) ? u : c;
    }
    final req = request!;
    return _parseRequestTime(req.updatedAt) ??
        _parseRequestTime(req.acceptedAt) ??
        _parseRequestTime(req.createdAt) ??
        DateTime.fromMillisecondsSinceEpoch(0);
  }

  static DateTime? _parseRequestTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw.trim());
  }
}

class _OrdersSectionState extends ConsumerState<OrdersSection> {
  List<_ActiveFeedItem> _mergedFeed(
    List<ClientOrder> orders,
    List<ServiceRequestModel> requests,
  ) {
    final items = <_ActiveFeedItem>[
      ...orders.map(_ActiveFeedItem.order),
      ...requests.map(_ActiveFeedItem.request),
    ];
    items.sort((a, b) => b.sortAt.compareTo(a.sortAt));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final clientOrdersAsync = ref.watch(activeClientOrdersProvider);
    final activeRequests = ref
        .watch(clientServiceRequestsProvider)
        .where(ChatInboxRules.serviceRequestInInbox)
        .toList();
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final cardsHeight = (260 + ((textScale - 1.0) * 96)).clamp(260.0, 360.0);

    return clientOrdersAsync.when(
      data: (orders) {
        final feed = _mergedFeed(orders, activeRequests);
        if (feed.isEmpty) {
          return const SizedBox.shrink();
        }

        return Container(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              SizedBox(
                height: cardsHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  itemCount: feed.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final item = feed[index];
                    if (item.isOrder) {
                      final order = item.order!;
                      return SizedBox(
                        width: 280,
                        child: OrderCard(
                          order: order,
                          onTap: () => _showOrderDetails(order),
                        ),
                      );
                    }
                    final req = item.request!;
                    return SizedBox(
                      width: 280,
                      child: _ActiveRequestCard(
                        request: req,
                        onTap: () => _openRequest(req),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
      loading: () {
        final feed = _mergedFeed(const [], activeRequests);
        if (feed.isEmpty) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              SizedBox(
                height: cardsHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  itemCount: feed.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final req = feed[index].request!;
                    return SizedBox(
                      width: 280,
                      child: _ActiveRequestCard(
                        request: req,
                        onTap: () => _openRequest(req),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
      error: (err, stack) {
        final feed = _mergedFeed(const [], activeRequests);
        if (feed.isEmpty) return const SizedBox.shrink();
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
              SizedBox(
                height: cardsHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                  itemCount: feed.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final req = feed[index].request!;
                    return SizedBox(
                      width: 280,
                      child: _ActiveRequestCard(
                        request: req,
                        onTap: () => _openRequest(req),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _openRequest(ServiceRequestModel req) {
    if (req.isOpen) {
      Navigator.of(context)
          .push(
            MaterialPageRoute(
              builder: (_) => ServiceRequestWaitingPage(request: req),
            ),
          )
          .then((_) {
        ref.read(clientServiceRequestsProvider.notifier).load();
      });
      return;
    }
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => ServiceRequestChatPage(
              requestId: req.id,
              isDriver: false,
              initialRequest: req,
            ),
          ),
        )
        .then((_) {
      ref.read(clientServiceRequestsProvider.notifier).load();
    });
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
                                    if (item.isVariablePrice) ...[
                                      Text(
                                        item.budgetHint.isNotEmpty
                                            ? item.budgetHint
                                            : formatOrderBudgetHint(
                                                isVariablePrice: true,
                                                budgetAmount:
                                                    item.resolvedBudgetAmount,
                                              ),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: primaryYellow,
                                        ),
                                      ),
                                    ] else ...[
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
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                    ],
                                  ],
                                ),
                                if (hasLineDiscount && !item.isVariablePrice)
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
                          if (!item.isVariablePrice &&
                              item.quantityLabel.isNotEmpty)
                            Text(
                              item.quantityLabel,
                              style: const TextStyle(
                                fontSize: 12,
                                color: greyText,
                              ),
                            ),
                          if (!item.isVariablePrice) const SizedBox(width: 10),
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

class _ActiveRequestCard extends StatelessWidget {
  const _ActiveRequestCard({
    required this.request,
    required this.onTap,
  });

  final ServiceRequestModel request;
  final VoidCallback onTap;

  Color get _statusColor {
    switch (request.status) {
      case 'open':
        return greyText;
      case 'claimed':
      case 'quoted':
        return const Color(0xFF0B7A6F);
      case 'accepted':
        return Colors.green.shade700;
      default:
        return primaryYellow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final idLabel = request.publicId.isNotEmpty
        ? request.publicId
        : '#${request.id}';
    final driverName = request.driver?.name;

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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            srTr('request_label', 'Request') + ' $idLabel',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: black,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            srStatusLabelShort(request.status),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _statusColor,
                            ),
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
                        color: _statusColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.handshake_outlined,
                        size: 16,
                        color: _statusColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(color: lightGrey, height: 1),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(Icons.notes_rounded, size: 14, color: primaryYellow),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        request.description,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: black,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                if (driverName != null && driverName.isNotEmpty)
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
                          driverName,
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
                else if (request.isOpen)
                  Row(
                    children: [
                      Icon(Icons.hourglass_top_rounded, size: 14, color: greyText),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          srTr('finding_driver_label', 'Finding a driver…'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: greyText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
}
