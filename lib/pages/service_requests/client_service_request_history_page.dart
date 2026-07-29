import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/gift_delivery_info.dart';
import 'package:food_app/widgets/gift_delivery_banner.dart';

/// Profile → My Requests: full history (not chat-inbox only).
class ClientServiceRequestHistoryPage extends ConsumerStatefulWidget {
  const ClientServiceRequestHistoryPage({super.key});

  @override
  ConsumerState<ClientServiceRequestHistoryPage> createState() =>
      _ClientServiceRequestHistoryPageState();
}

class _ClientServiceRequestHistoryPageState
    extends ConsumerState<ClientServiceRequestHistoryPage> {
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _page = 0;
  String? _error;
  List<ServiceRequestModel> _items = const [];
  final _scrollController = ScrollController();
  bool _resetInFlight = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(reset: true));
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 240) {
      _load(reset: false);
    }
  }

  Future<void> _load({bool reset = true}) async {
    if (reset) {
      if (_resetInFlight) return;
      _resetInFlight = true;
      setState(() {
        _loading = true;
        _error = null;
        _page = 0;
        _hasMore = true;
      });
    } else {
      if (_loading || _loadingMore || !_hasMore || _resetInFlight) return;
      setState(() => _loadingMore = true);
    }

    final nextPage = reset ? 1 : _page + 1;
    try {
      final result = await ref
          .read(serviceRequestRepositoryProvider)
          .clientHistory(page: nextPage, perPage: 10);
      if (!mounted) return;

      if (result['success'] == true) {
        final pageItems = List<ServiceRequestModel>.from(
          result['requests'] as List<ServiceRequestModel>? ?? const [],
        );
        final hasMore = result['has_more'] == true;
        setState(() {
          if (reset) {
            _items = pageItems;
            _hasMore = hasMore;
          } else {
            final existingIds = _items.map((e) => e.id).toSet();
            final newItems =
                pageItems.where((e) => !existingIds.contains(e.id)).toList();
            _items = [..._items, ...newItems];
            _hasMore = hasMore && newItems.isNotEmpty;
          }
          _page = nextPage;
          _loading = false;
          _loadingMore = false;
          _error = null;
        });
      } else {
        setState(() {
          if (reset) {
            _error = result['error_key']?.toString() ?? 'error.generic';
            _items = const [];
          }
          _loading = false;
          _loadingMore = false;
        });
      }
    } finally {
      if (reset) _resetInFlight = false;
    }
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

  void _open(ServiceRequestModel req) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceRequestChatPage(
          requestId: req.id,
          isDriver: false,
          initialRequest: req,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: AppColors.appBar,
        foregroundColor: AppColors.onAppBar,
        title: Text(srTr('history_title', 'My Requests')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () => _load(reset: true),
              child: _error != null
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Text(
                            srTr('history_error', 'Could not load requests'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Center(
                          child: TextButton(
                            onPressed: () => _load(reset: true),
                            child: Text(srTr('retry', 'Retry')),
                          ),
                        ),
                      ],
                    )
                  : _items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.25,
                            ),
                            Icon(
                              Icons.handshake_outlined,
                              size: 56,
                              color: AppColors.muted.withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 12),
                            Center(
                              child: Text(
                                srTr('history_empty', 'No requests yet'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
                          itemCount: _items.length + (_loadingMore ? 1 : 0),
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            if (index >= _items.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(vertical: 16),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              );
                            }
                            final req = _items[index];
                            final gift = GiftDeliveryInfo.fromPayload(
                              isGift: req.isGift,
                              recipientName: req.recipientName,
                              recipientPhone: req.recipientPhone,
                              locationNotes: req.locationNotes,
                              senderName: srTr('you_label', 'You'),
                              recipientAddress:
                                  req.addressFull ?? req.addressApprox,
                            );
                            return Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _open(req),
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '#${req.id}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: _statusColor(req.status)
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                            ),
                                            child: Text(
                                              srStatusLabelShort(req.status),
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    _statusColor(req.status),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        req.description,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: AppColors.body,
                                        ),
                                      ),
                                      if (gift.isGift) ...[
                                        const SizedBox(height: 10),
                                        GiftDeliveryBanner(
                                          info: gift,
                                          compact: true,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
            ),
    );
  }
}
