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
import 'package:food_app/widgets/home_page/api_section_width_reveal.dart';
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
    final cardsHeight = (196 + ((textScale - 1.0) * 64)).clamp(184.0, 268.0);

    Widget feedList(List<_ActiveFeedItem> feed) {
      return Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: SizedBox(
          height: cardsHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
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
      );
    }

    final feed = clientOrdersAsync.when(
      data: (orders) => _mergedFeed(orders, activeRequests),
      loading: () => _mergedFeed(const [], activeRequests),
      error: (_, __) => _mergedFeed(const [], activeRequests),
    );

    return ApiSectionWidthReveal(
      visible: feed.isNotEmpty,
      child: feed.isEmpty ? const SizedBox.shrink() : feedList(feed),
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

  /// Open details immediately; page shows skeleton while fetching full order.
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
        return AppColors.primary;
      case 'claimed':
      case 'quoted':
        return const Color(0xFF0B7A6F);
      case 'accepted':
      case 'delivered':
        return Colors.green.shade700;
      case 'completed':
        return Colors.green.shade800;
      default:
        return primaryYellow;
    }
  }

  IconData get _statusIcon {
    switch (request.status) {
      case 'open':
        return Icons.hourglass_top_rounded;
      case 'claimed':
      case 'quoted':
        return Icons.handshake_outlined;
      case 'accepted':
        return Icons.delivery_dining_rounded;
      case 'delivered':
        return Icons.task_alt_outlined;
      case 'completed':
        return Icons.check_circle_rounded;
      default:
        return Icons.handshake_outlined;
    }
  }

  /// 0 finding · 1 agree price · 2 in progress
  int get _step {
    switch (request.status) {
      case 'open':
        return 0;
      case 'claimed':
      case 'quoted':
        return 1;
      case 'accepted':
      case 'delivered':
        return 2;
      case 'completed':
        return 3;
      default:
        return 0;
    }
  }

  String get _headline {
    switch (request.status) {
      case 'open':
        return srTr('finding_driver_label', 'Finding a driver…');
      case 'claimed':
      case 'quoted':
        return srTr('active_card_agree_price', 'Agree on a price');
      case 'accepted':
        return srTr('active_card_in_progress', 'In progress');
      case 'delivered':
        return srTr('active_card_confirm_receipt', 'Confirm receipt');
      default:
        return srStatusLabelShort(request.status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final idLabel = request.publicId.isNotEmpty
        ? request.publicId
        : '#${request.id}';
    final driverName = request.driver?.name;
    final step = _step;
    final color = _statusColor;
    final showStepper = request.status != 'cancelled';

    return Container(
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: black.withValues(alpha: 0.07),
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
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(_statusIcon, size: 22, color: color),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _headline,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                              color: color,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${srTr('request_label', 'Request')} $idLabel',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (showStepper) ...[
                  const SizedBox(height: 10),
                  _RequestStatusStepper(
                    activeStep: step.clamp(0, 2),
                    completed: step >= 3,
                    accent: color,
                  ),
                ],
                const SizedBox(height: 8),
                Flexible(
                  child: Text(
                    request.description,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: AppColors.ink,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        driverName != null && driverName.isNotEmpty
                            ? driverName
                            : (request.isOpen
                                ? srTr(
                                    'finding_driver_label',
                                    'Finding a driver…',
                                  )
                                : srTr('request_label', 'Request')),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: driverName != null && driverName.isNotEmpty
                              ? Colors.green.shade700
                              : AppColors.muted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        request.isOpen
                            ? orderTr('order.active_card.view', 'View')
                            : srTr('active_card_open_chat', 'Chat'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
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

class _RequestStatusStepper extends StatelessWidget {
  const _RequestStatusStepper({
    required this.activeStep,
    required this.completed,
    required this.accent,
  });

  final int activeStep;
  final bool completed;
  final Color accent;

  String _label(int i) {
    switch (i) {
      case 0:
        return srTr('active_card_step_find', 'Find');
      case 1:
        return srTr('active_card_step_price', 'Price');
      case 2:
        return srTr('active_card_step_do', 'Doing');
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    const stepCount = 3;
    return Column(
      children: [
        SizedBox(
          height: 14,
          child: Row(
            children: [
              for (var i = 0; i < stepCount; i++) ...[
                if (i > 0)
                  Expanded(
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: (completed || i <= activeStep)
                            ? accent
                            : lightGrey,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Container(
                  width: (!completed && i == activeStep) ? 12 : 9,
                  height: (!completed && i == activeStep) ? 12 : 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (completed || i <= activeStep)
                        ? accent
                        : Colors.white,
                    border: Border.all(
                      color: (completed || i <= activeStep)
                          ? accent
                          : lightGrey,
                      width: (!completed && i == activeStep) ? 2.5 : 1.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < stepCount; i++)
              Expanded(
                child: Text(
                  _label(i),
                  textAlign: i == 0
                      ? TextAlign.start
                      : (i == stepCount - 1
                          ? TextAlign.end
                          : TextAlign.center),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: (completed || i == activeStep)
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: (completed || i <= activeStep)
                        ? AppColors.ink
                        : AppColors.mutedSoft,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
