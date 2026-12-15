import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/models/order_model.dart';
import 'package:food_app/pages/orders/order_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/order_chat_local_store.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/home_page/client_floating_nav_bar.dart';
import 'package:food_app/widgets/service_requests/driver_service_request_card.dart';
import 'package:easy_localization/easy_localization.dart';

/// Driver tab: chats for grocery orders + service requests (no open claim list).
class DriverMessagesPage extends ConsumerStatefulWidget {
  const DriverMessagesPage({super.key});

  @override
  ConsumerState<DriverMessagesPage> createState() => _DriverMessagesPageState();
}

class _DriverMessagesPageState extends ConsumerState<DriverMessagesPage> {
  /// Thin indicator only — never wipe the list while refreshing.
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh(silent: true));
  }

  Future<void> _refresh({bool silent = false}) async {
    if (_refreshing) return;
    if (!silent && mounted) setState(() => _refreshing = true);
    try {
      // Cache first (same as client Chats) — no empty flash after hot restart.
      await Future.wait([
        ref.read(myOrdersProvider.notifier).ensureHydrated(),
        ref.read(driverServiceRequestsProvider.notifier).ensureHydrated(),
        _hydrateOrderInbox(),
      ]);
      await Future.wait([
        ref.read(driverServiceRequestsProvider.notifier).load(),
        _ensureMyOrdersLoaded(),
      ]);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _hydrateOrderInbox() async {
    final cached = await OrderChatLocalStore.instance.loadDriverInbox();
    if (cached.isEmpty) return;
    final existing = ref.read(myOrdersProvider);
    final byId = {for (final o in existing) o.id: o};
    for (final o in cached) {
      byId[o.id] = o;
    }
    ref.read(myOrdersProvider.notifier).state = byId.values.toList();
  }

  Future<void> _ensureMyOrdersLoaded() async {
    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      final result = await deliveryRepo.getMyOrders(
        page: 1,
        perPage: 30,
        chatInbox: true,
      );
      if (result['success'] != true) return;
      final dynamic data = result['data'];
      List<Order> inboxOrders = [];
      if (data is List<Order>) {
        inboxOrders = data;
      } else if (data is List) {
        inboxOrders = data
            .whereType<Map>()
            .map((e) => Order.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      final live =
          inboxOrders.where(ChatInboxRules.driverOrderInInbox).toList();
      await OrderChatLocalStore.instance.saveDriverInbox(live);

      // Keep delivered/cancelled for My Orders history; drop expired accepted.
      final existing = ref.read(myOrdersProvider);
      final byId = <int, Order>{
        for (final o in existing)
          if (o.status != OrderStatus.accepted ||
              ChatInboxRules.driverOrderInInbox(o))
            o.id: o,
      };
      // Remove accepted not in the fresh inbox payload (closed server-side).
      byId.removeWhere(
        (id, o) =>
            o.status == OrderStatus.accepted &&
            !live.any((x) => x.id == id),
      );
      for (final o in live) {
        byId[o.id] = o;
      }
      ref.read(myOrdersProvider.notifier).state = byId.values.toList();
    } catch (_) {}
  }

  List<Order> get _chatOrders {
    final orders = ref.watch(myOrdersProvider);
    return orders.where(ChatInboxRules.driverOrderInInbox).toList()
      ..sort((a, b) {
        final at = a.acceptedDate ??
            a.createdAt ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final bt = b.acceptedDate ??
            b.createdAt ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return bt.compareTo(at);
      });
  }

  @override
  Widget build(BuildContext context) {
    final mineRequests = ref.watch(driverServiceRequestsProvider);
    final chatRequests =
        mineRequests.where(ChatInboxRules.serviceRequestInInbox).toList();
    final orders = _chatOrders;
    final empty = orders.isEmpty && chatRequests.isEmpty;

    return ColoredBox(
      color: AppColors.canvas,
      child: Column(
        children: [
          Material(
            color: AppColors.canvas,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        srTr('messages_title', 'Messages'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    if (_refreshing)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (_refreshing && !empty)
            const LinearProgressIndicator(minHeight: 2),
          Expanded(
            child: ColoredBox(
              color: AppColors.canvas,
              child: RefreshIndicator(
                onRefresh: () => _refresh(silent: false),
                child: empty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(
                          bottom: ClientFloatingNavBar.contentClearance,
                        ),
                        children: [
                          const SizedBox(height: 120),
                          Center(
                            child: Text(
                              srTr(
                                'no_messages',
                                'No chats yet — accept an order or request first.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(
                          14,
                          14,
                          14,
                          14 + ClientFloatingNavBar.contentClearance,
                        ),
                        children: [
                          if (orders.isNotEmpty) ...[
                            Text(
                              srTr('order_chats', 'Order chats'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final order in orders) ...[
                              _MessageTile(
                                title: 'order_details_page.order'.tr(
                                  namedArgs: {'id': order.displayId},
                                ),
                                subtitle: order.customerName,
                                badge: order.status == OrderStatus.accepted
                                    ? srTr(
                                        'status_in_delivery',
                                        'In delivery',
                                      )
                                    : srTr('status_delivered', 'Delivered'),
                                icon: Icons.shopping_bag_outlined,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => OrderChatPage(
                                        orderId: order.id,
                                        isDriver: true,
                                        peerName: order.customerName,
                                        orderLabel: order.displayId,
                                        allowSend:
                                            ChatInboxRules.driverOrderInInbox(
                                          order,
                                        ),
                                        openedAt: order.createdAt,
                                      ),
                                    ),
                                  ).then((_) => _refresh(silent: true));
                                },
                              ),
                              const SizedBox(height: 10),
                            ],
                            const SizedBox(height: 8),
                          ],
                          if (chatRequests.isNotEmpty) ...[
                            Text(
                              srTr('request_chats', 'Request chats'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                                color: AppColors.muted,
                              ),
                            ),
                            const SizedBox(height: 8),
                            for (final req in chatRequests) ...[
                              DriverServiceRequestCard(
                                request: req,
                                compact: true,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => ServiceRequestChatPage(
                                        requestId: req.id,
                                        isDriver: true,
                                        initialRequest: req,
                                      ),
                                    ),
                                  ).then((_) => _refresh(silent: true));
                                },
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                        ],
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageTile extends StatelessWidget {
  const _MessageTile({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                child: Icon(icon, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                badge,
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
