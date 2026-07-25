import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/theme/app_colors.dart';

/// Open service requests block shown on the Available (orders) tab.
class AvailableOpenRequestsSection extends ConsumerStatefulWidget {
  const AvailableOpenRequestsSection({super.key});

  @override
  ConsumerState<AvailableOpenRequestsSection> createState() =>
      _AvailableOpenRequestsSectionState();
}

class _AvailableOpenRequestsSectionState
    extends ConsumerState<AvailableOpenRequestsSection> {
  final Set<int> _claiming = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final loc = ref.read(selectedLocationProvider) ??
        ref.read(currentLocationProvider).valueOrNull;
    await ref.read(openServiceRequestsProvider.notifier).load(
          latitude: loc?.latitude,
          longitude: loc?.longitude,
        );
  }

  Future<void> _showGoneDialog({
    required String title,
    required String body,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(srTr('ok', 'OK')),
          ),
        ],
      ),
    );
  }

  Future<void> _claim(ServiceRequestModel req) async {
    if (_claiming.contains(req.id)) return;
    setState(() => _claiming.add(req.id));
    try {
      final repo = ref.read(serviceRequestRepositoryProvider);
      final result = await repo.claim(req.id);
      if (!mounted) return;
      if (result['success'] == true && result['request'] is ServiceRequestModel) {
        final claimed = result['request'] as ServiceRequestModel;
        ref.read(openServiceRequestsProvider.notifier).removeById(req.id);
        Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ServiceRequestChatPage(
              requestId: claimed.id,
              isDriver: true,
              initialRequest: claimed,
            ),
          ),
        );
      } else {
        final key = result['error_key']?.toString() ?? '';
        ref.read(openServiceRequestsProvider.notifier).removeById(req.id);
        if (key == 'api.service_request_cancelled') {
          await _showGoneDialog(
            title: srTr(
              'request_cancelled_by_client_title',
              'Request cancelled',
            ),
            body: srTr(
              'request_cancelled_by_client_body',
              'This request was cancelled by the client.',
            ),
          );
        } else if (key == 'api.service_request_expired') {
          await _showGoneDialog(
            title: srTr('request_expired_title', 'Request expired'),
            body: srTr(
              'request_expired_body',
              'This request is no longer available.',
            ),
          );
        } else if (key == 'api.already_accepted') {
          await _showGoneDialog(
            title: srTr('request_taken_title', 'Already taken'),
            body: srTr(
              'request_taken_body',
              'Another driver already accepted this request.',
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(key.isNotEmpty ? key : 'Could not claim request'),
            ),
          );
        }
        await _load();
      }
    } finally {
      if (mounted) setState(() => _claiming.remove(req.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(openServiceRequestsProvider);
    if (open.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          srTr('open_requests_section', 'Open requests'),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
        for (final req in open.take(10)) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.hairline),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        req.publicId.isNotEmpty ? req.publicId : '#${req.id}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        req.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed:
                      _claiming.contains(req.id) ? null : () => _claim(req),
                  child: _claiming.contains(req.id)
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(srTr('accept', 'Accept')),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(
          srTr('store_orders_section', 'Store orders'),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}
