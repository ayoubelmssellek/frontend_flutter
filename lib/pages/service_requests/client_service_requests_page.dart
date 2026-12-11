import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/orders/order_chat_page.dart';
import 'package:food_app/pages/service_requests/create_service_request_page.dart';
import 'package:food_app/pages/service_requests/driver_request_history_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/chat_unread_provider.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/active_route.dart';
import 'package:food_app/services/order_chat_local_store.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/service_requests/peer_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class _ChatThread {
  const _ChatThread({
    required this.key,
    required this.requests,
    required this.primary,
  });

  /// `open_{id}` or `driver_{id}`
  final String key;
  final List<ServiceRequestModel> requests;
  final ServiceRequestModel primary;
}

class ClientServiceRequestsPage extends ConsumerStatefulWidget {
  const ClientServiceRequestsPage({super.key});

  @override
  ConsumerState<ClientServiceRequestsPage> createState() =>
      _ClientServiceRequestsPageState();
}

class _ClientServiceRequestsPageState
    extends ConsumerState<ClientServiceRequestsPage> {
  /// True only while refreshing an already-visible list (thin top bar).
  bool _refreshing = false;
  List<ClientOrder> _inboxOrders = const [];

  @override
  void initState() {
    super.initState();
    ActiveRoute.enter(ActiveRoute.clientChats);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // User opened Chats — clear the bottom-nav red dot.
      ref.read(chatUnreadProvider.notifier).clearAll();
      _load(silent: true);
    });
  }

  @override
  void dispose() {
    ActiveRoute.leave(ActiveRoute.clientChats);
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _refreshing = true);
    // Cache first — request + order sections (parity with driver Messages).
    await Future.wait([
      ref.read(clientServiceRequestsProvider.notifier).ensureHydrated(),
      _hydrateOrderInbox(),
    ]);
    await Future.wait([
      ref.read(clientServiceRequestsProvider.notifier).load(),
      _loadOrderChats(),
    ]);
    if (mounted) setState(() => _refreshing = false);
  }

  Future<void> _hydrateOrderInbox() async {
    final cached = await OrderChatLocalStore.instance.loadClientInbox();
    if (!mounted || cached.isEmpty) return;
    setState(() => _inboxOrders = cached);
  }

  Future<void> _loadOrderChats() async {
    final clientId = ref.read(clientIdProvider);
    if (clientId == 0) return;
    try {
      final page = await ref.read(orderRepositoryProvider).getClientOrdersPage(
            page: 1,
            perPage: 30,
            chatInbox: true,
            caller: 'clientChatsInbox',
          );
      final live =
          page.orders.where(ChatInboxRules.clientOrderInInbox).toList();
      await OrderChatLocalStore.instance.saveClientInbox(live);
      if (mounted) setState(() => _inboxOrders = live);
    } catch (_) {
      // Keep hydrated inbox on error.
    }
  }

  List<ClientOrder> _chatOrders() {
    return List<ClientOrder>.from(_inboxOrders)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }

  DateTime? _parseTime(ServiceRequestModel r) {
    final raw = r.updatedAt ?? r.createdAt;
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  /// One row per driver (WhatsApp-style). Only active inbox threads.
  List<_ChatThread> _groupThreads(List<ServiceRequestModel> items) {
    final active = items.where(ChatInboxRules.serviceRequestInInbox).toList();
    final openRows = <_ChatThread>[];
    final byDriver = <int, List<ServiceRequestModel>>{};

    for (final r in active) {
      final driverId = r.driver?.id ?? 0;
      if (driverId <= 0 || r.isOpen) {
        openRows.add(
          _ChatThread(key: 'open_${r.id}', requests: [r], primary: r),
        );
        continue;
      }
      byDriver.putIfAbsent(driverId, () => []).add(r);
    }

    final driverThreads = <_ChatThread>[];
    for (final entry in byDriver.entries) {
      final list = List<ServiceRequestModel>.from(entry.value);
      list.sort((a, b) {
        // Prefer awaiting-confirm so Confirm is one tap away.
        if (a.isDelivered != b.isDelivered) {
          return a.isDelivered ? -1 : 1;
        }
        final ta = _parseTime(a) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final tb = _parseTime(b) ?? DateTime.fromMillisecondsSinceEpoch(0);
        final byTime = tb.compareTo(ta);
        if (byTime != 0) return byTime;
        return b.id.compareTo(a.id);
      });
      driverThreads.add(
        _ChatThread(
          key: 'driver_${entry.key}',
          requests: list,
          primary: list.first,
        ),
      );
    }

    driverThreads.sort((a, b) {
      final ta =
          _parseTime(a.primary) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final tb =
          _parseTime(b.primary) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final byTime = tb.compareTo(ta);
      if (byTime != 0) return byTime;
      return b.primary.id.compareTo(a.primary.id);
    });

    openRows.sort((a, b) {
      final ta =
          _parseTime(a.primary) ?? DateTime.fromMillisecondsSinceEpoch(0);
      final tb =
          _parseTime(b.primary) ?? DateTime.fromMillisecondsSinceEpoch(0);
      return tb.compareTo(ta);
    });

    return [...driverThreads, ...openRows];
  }

  void _open(ServiceRequestModel req) {
    if (req.isOpen) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ServiceRequestWaitingPage(request: req),
        ),
      ).then((_) => _load(silent: true));
      return;
    }
        // Open live chats + delivered (awaiting confirm) even if age edge-cases.
    if (!ChatInboxRules.serviceRequestInInbox(req) &&
        !ChatInboxRules.serviceRequestChatOpen(req) &&
        !req.isDelivered) {
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceRequestChatPage(
          requestId: req.id,
          isDriver: false,
          initialRequest: req,
        ),
      ),
    ).then((_) => _load(silent: true));
  }

  void _openThread(_ChatThread thread) => _open(thread.primary);

  void _openOrderChat(ClientOrder order) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => OrderChatPage(
          orderId: order.id,
          isDriver: false,
          peerName: order.deliveryDriver?.name,
          peerAvatar: order.deliveryDriver?.avatar,
          orderLabel: '#${order.displayOrderId}',
          allowSend: ChatInboxRules.clientOrderInInbox(order),
          openedAt: order.createdAt,
        ),
      ),
    ).then((_) => _load(silent: true));
  }

  void _openDriverHistory(_ChatThread thread) {
    final name = _peerLabel(thread.primary);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DriverRequestHistoryPage(
          driverName: name,
          requests: thread.requests,
          currentRequestId: thread.primary.id,
        ),
      ),
    ).then((_) => _load(silent: true));
  }

  String _statusLabel(String status) {
    if (status == 'delivered') {
      return srTr('status_confirm_receipt', 'Confirm receipt');
    }
    return srStatusLabelShort(status);
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'open':
        return AppColors.muted;
      case 'claimed':
      case 'quoted':
        return const Color(0xFF0B7A6F);
      case 'accepted':
      case 'delivered':
        return const Color(0xFFC97800);
      case 'completed':
        return AppColors.success;
      case 'cancelled':
        return AppColors.muted;
      default:
        return AppColors.primary;
    }
  }

  String _peerLabel(ServiceRequestModel req) {
    final name = req.driver?.name;
    if (name != null && name.isNotEmpty) return name;
    if (req.isOpen) return srTr('finding_driver_label', 'Finding a driver…');
    return srTr('request_chat', 'Request chat');
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
          color: AppColors.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(clientServiceRequestsProvider);
    final threads = _groupThreads(items);
    final orderChats = _chatOrders();
    final empty = threads.isEmpty && orderChats.isEmpty;

    return Directionality(
      textDirection: srTextDirection(context),
      child: Scaffold(
        backgroundColor: AppColors.cream,
        appBar: AppBar(
          backgroundColor: AppColors.appBar,
          foregroundColor: AppColors.onAppBar,
          title: Text(srTr('chats_title', 'Chats')),
          bottom: _refreshing
              ? const PreferredSize(
                  preferredSize: Size.fromHeight(2),
                  child: LinearProgressIndicator(
                    minHeight: 2,
                    color: AppColors.primary,
                    backgroundColor: Colors.transparent,
                  ),
                )
              : null,
        ),
        body: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () => _load(silent: false),
          child: empty
              ? ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    SizedBox(height: MediaQuery.of(context).size.height * 0.22),
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 48,
                      color: AppColors.muted.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      srTr('no_chats', 'No chats yet'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      srTr(
                        'no_chats_hint',
                        'Order and request chats with your driver appear here.',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                )
              : ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                  children: [
                    if (orderChats.isNotEmpty) ...[
                      _sectionHeader(srTr('order_chats', 'Order chats')),
                      for (final order in orderChats) ...[
                        _OrderChatTile(
                          order: order,
                          onTap: () => _openOrderChat(order),
                        ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 6),
                    ],
                    if (threads.isNotEmpty) ...[
                      _sectionHeader(srTr('request_chats', 'Request chats')),
                      for (final thread in threads) ...[
                        _RequestChatTile(
                          thread: thread,
                          peerLabel: _peerLabel(thread.primary),
                          statusLabel: _statusLabel(thread.primary.status),
                          statusColor: _statusColor(thread.primary.status),
                          onTap: () => _openThread(thread),
                          onHistory: thread.requests.length > 1
                              ? () => _openDriverHistory(thread)
                              : null,
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _OrderChatTile extends StatelessWidget {
  const _OrderChatTile({required this.order, required this.onTap});

  final ClientOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final driver = order.deliveryDriver;
    final title = (driver != null && driver.name.trim().isNotEmpty)
        ? driver.name
        : srTr('order_chat', 'Order chat');
    final badge = order.status == OrderStatus.accepted
        ? srTr('status_in_delivery', 'In delivery')
        : srTr('status_delivered', 'Delivered');

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              PeerAvatar(
                name: title,
                avatarUrl: driver?.avatar,
                radius: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        Text(
                          badge,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFC97800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${srTr('order_label', 'Order')} #${order.displayOrderId}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestChatTile extends StatelessWidget {
  const _RequestChatTile({
    required this.thread,
    required this.peerLabel,
    required this.statusLabel,
    required this.statusColor,
    required this.onTap,
    this.onHistory,
  });

  final _ChatThread thread;
  final String peerLabel;
  final String statusLabel;
  final Color statusColor;
  final VoidCallback onTap;
  final VoidCallback? onHistory;

  @override
  Widget build(BuildContext context) {
    final req = thread.primary;
    final count = thread.requests.length;

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              PeerAvatar(
                name: peerLabel,
                avatarUrl: req.driver?.avatar,
                radius: 24,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            peerLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.start,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      req.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.start,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                    if (count > 1) ...[
                      const SizedBox(height: 2),
                      Text(
                        srTr(
                          'requests_count',
                          '$count requests',
                          namedArgs: {'count': '$count'},
                        ),
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.mutedSoft,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onHistory != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: srTr('view_all_requests', 'View all requests'),
                  onPressed: onHistory,
                  icon: const Icon(
                    Icons.list_alt_rounded,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
