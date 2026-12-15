import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/home_page/client_floating_nav_bar.dart';
import 'package:food_app/widgets/service_requests/driver_service_request_card.dart';

/// Driver My Orders → Requests tab / history of claimed service requests.
class DriverServiceRequestHistoryListPage extends ConsumerStatefulWidget {
  const DriverServiceRequestHistoryListPage({super.key});

  @override
  ConsumerState<DriverServiceRequestHistoryListPage> createState() =>
      _DriverServiceRequestHistoryListPageState();
}

class _DriverServiceRequestHistoryListPageState
    extends ConsumerState<DriverServiceRequestHistoryListPage> {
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
          .driverHistory(page: nextPage, perPage: 10);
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

  void _open(ServiceRequestModel req) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceRequestChatPage(
          requestId: req.id,
          isDriver: true,
          initialRequest: req,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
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
                      height: MediaQuery.of(context).size.height * 0.2,
                    ),
                    Icon(
                      Icons.handshake_outlined,
                      size: 56,
                      color: AppColors.muted.withValues(alpha: 0.5),
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: Text(
                        srTr(
                          'driver_history_empty',
                          'No service requests yet',
                        ),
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
                  padding: const EdgeInsets.fromLTRB(
                    14,
                    12,
                    14,
                    24 + ClientFloatingNavBar.contentClearance,
                  ),
                  itemCount: _items.length + (_loadingMore ? 1 : 0),
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    if (index >= _items.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final req = _items[index];
                    return DriverServiceRequestCard(
                      request: req,
                      onTap: () => _open(req),
                      onPrimaryAction: () => _open(req),
                    );
                  },
                ),
    );
  }
}
