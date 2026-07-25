import 'package:flutter/material.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/theme/app_colors.dart';

/// Scrollable + searchable list of requests with one driver (scales to many).
class DriverRequestHistoryPage extends StatefulWidget {
  const DriverRequestHistoryPage({
    super.key,
    required this.driverName,
    required this.requests,
    this.currentRequestId,
  });

  final String driverName;
  final List<ServiceRequestModel> requests;
  final int? currentRequestId;

  @override
  State<DriverRequestHistoryPage> createState() =>
      _DriverRequestHistoryPageState();
}

class _DriverRequestHistoryPageState extends State<DriverRequestHistoryPage> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<ServiceRequestModel> get _filtered {
    final q = _query.trim().toLowerCase();
    final list = List<ServiceRequestModel>.from(widget.requests);
    if (q.isEmpty) return list;
    return list.where((r) {
      final desc = r.description.toLowerCase();
      final status = srStatusLabelShort(r.status).toLowerCase();
      final id = '#${r.id}';
      return desc.contains(q) || status.contains(q) || id.contains(q);
    }).toList();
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
    if (!req.canChat &&
        !req.isDelivered &&
        !req.isCompleted &&
        !req.isCancelled) {
      return;
    }
    // Always replace this page so switching chats does not stack
    // (Chats list → one chat; one Back returns to the list).
    Navigator.pushReplacement(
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
    final filtered = _filtered;

    return Directionality(
      textDirection: srTextDirection(context),
      child: Scaffold(
        backgroundColor: AppColors.cream,
        appBar: AppBar(
          backgroundColor: AppColors.appBar,
          foregroundColor: AppColors.onAppBar,
          title: Text(
            srTr(
              'requests_with',
              'Requests with {name}',
              namedArgs: {'name': widget.driverName},
            ),
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: TextField(
                controller: _searchCtrl,
                textAlign: TextAlign.start,
                textDirection: srTextDirection(context),
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(
                  hintText: srTr('search_requests', 'Search requests'),
                  prefixIcon: const Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  srTr(
                    'requests_count',
                    '${filtered.length} requests',
                    namedArgs: {'count': '${filtered.length}'},
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        srTr('no_matching_requests', 'No matching requests'),
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final r = filtered[index];
                        final active = r.id == widget.currentRequestId;
                        final statusColor = _statusColor(r.status);

                        return Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _open(r),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: active
                                    ? Border.all(
                                        color: AppColors.primary,
                                        width: 1.5,
                                      )
                                    : null,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '#${r.id}',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        srStatusLabelShort(r.status),
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: statusColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    r.description,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.start,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 14,
                                      color: AppColors.ink,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
