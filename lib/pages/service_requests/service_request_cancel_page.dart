import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/theme/app_colors.dart';

class _CancelReasonOption {
  final String key;
  final String titleFallback;
  final String subtitleFallback;
  final String apiValue;
  final IconData icon;

  const _CancelReasonOption({
    required this.key,
    required this.titleFallback,
    required this.subtitleFallback,
    required this.apiValue,
    required this.icon,
  });
}

/// Same pattern as grocery [OrderHelpPage]: reasons + custom text → cancel API.
class ServiceRequestCancelPage extends ConsumerStatefulWidget {
  const ServiceRequestCancelPage({
    super.key,
    required this.request,
    this.isDriver = false,
  });

  final ServiceRequestModel request;
  final bool isDriver;

  @override
  ConsumerState<ServiceRequestCancelPage> createState() =>
      _ServiceRequestCancelPageState();
}

class _ServiceRequestCancelPageState
    extends ConsumerState<ServiceRequestCancelPage> {
  final TextEditingController _customReasonController = TextEditingController();

  static const _clientReasons = <_CancelReasonOption>[
    _CancelReasonOption(
      key: 'changed_mind',
      titleFallback: 'Changed my mind',
      subtitleFallback: 'I no longer need this request.',
      apiValue: 'Changed my mind',
      icon: Icons.schedule_rounded,
    ),
    _CancelReasonOption(
      key: 'wrong_details',
      titleFallback: 'Wrong details',
      subtitleFallback: 'Address or description needs to change.',
      apiValue: 'Wrong details',
      icon: Icons.edit_location_alt_outlined,
    ),
    _CancelReasonOption(
      key: 'by_mistake',
      titleFallback: 'Created by mistake',
      subtitleFallback: 'This request was submitted unintentionally.',
      apiValue: 'Created by mistake',
      icon: Icons.error_outline_rounded,
    ),
    _CancelReasonOption(
      key: 'found_elsewhere',
      titleFallback: 'Found another way',
      subtitleFallback: 'I already solved it outside the app.',
      apiValue: 'Found another way',
      icon: Icons.alt_route_rounded,
    ),
    _CancelReasonOption(
      key: 'taking_too_long',
      titleFallback: 'Taking too long',
      subtitleFallback: 'No driver accepted in time.',
      apiValue: 'Taking too long',
      icon: Icons.hourglass_empty_rounded,
    ),
  ];

  static const _driverReasons = <_CancelReasonOption>[
    _CancelReasonOption(
      key: 'client_not_interested',
      titleFallback: 'Client not interested',
      subtitleFallback: 'The client no longer wants this request.',
      apiValue: 'Client not interested',
      icon: Icons.person_off_outlined,
    ),
    _CancelReasonOption(
      key: 'client_unreachable',
      titleFallback: 'Client unreachable',
      subtitleFallback: 'Could not reach the client in chat.',
      apiValue: 'Client unreachable',
      icon: Icons.phone_disabled_outlined,
    ),
    _CancelReasonOption(
      key: 'cannot_complete',
      titleFallback: 'Cannot complete',
      subtitleFallback: 'Unable to finish this job safely.',
      apiValue: 'Cannot complete',
      icon: Icons.block_outlined,
    ),
    _CancelReasonOption(
      key: 'unsafe_route',
      titleFallback: 'Route blocked / unsafe',
      subtitleFallback: 'Pickup or drop-off is not reachable.',
      apiValue: 'Route blocked / unsafe',
      icon: Icons.warning_amber_rounded,
    ),
    _CancelReasonOption(
      key: 'emergency',
      titleFallback: 'Emergency',
      subtitleFallback: 'I need to stop for an emergency.',
      apiValue: 'Emergency',
      icon: Icons.local_hospital_outlined,
    ),
  ];

  String? _selectedReasonKey;
  bool _isSubmitting = false;

  List<_CancelReasonOption> get _reasons =>
      widget.isDriver ? _driverReasons : _clientReasons;

  bool get _canCancel {
    final r = widget.request;
    if (widget.isDriver) {
      return r.isClaimed || r.isQuoted || r.isAccepted;
    }
    return r.isOpen || r.isClaimed || r.isQuoted;
  }

  @override
  void dispose() {
    _customReasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_canCancel) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr(
              'cancel_page.cannot_cancel',
              'This request can no longer be cancelled.',
            ),
          ),
        ),
      );
      return;
    }

    final custom = _customReasonController.text.trim();
    if (custom.isEmpty && _selectedReasonKey == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr(
              'cancel_page.select_reason',
              'Please select a cancellation reason or write your own.',
            ),
          ),
        ),
      );
      return;
    }

    final selected = _selectedReasonKey == null
        ? null
        : _reasons.firstWhere(
            (r) => r.key == _selectedReasonKey,
            orElse: () => _reasons.first,
          );
    final reason = custom.isNotEmpty ? custom : (selected?.apiValue ?? custom);

    setState(() => _isSubmitting = true);
    try {
      final repo = ref.read(serviceRequestRepositoryProvider);
      final result = await repo.cancel(widget.request.id, reason: reason);
      if (!mounted) return;
      if (result['success'] == true) {
        if (widget.isDriver) {
          await ref.read(driverServiceRequestsProvider.notifier).load();
        } else {
          await ref.read(clientServiceRequestsProvider.notifier).load();
        }
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              srTr('cancel_page.success', 'Request cancelled'),
            ),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['error_key']?.toString() ??
                srTr('cancel_page.failed', 'Could not cancel request'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.request.publicId.isNotEmpty
        ? widget.request.publicId
        : '#${widget.request.id}';

    return Directionality(
      textDirection: srTextDirection(context),
      child: Scaffold(
        backgroundColor: AppColors.cream,
        appBar: AppBar(
          backgroundColor: AppColors.appBar,
          foregroundColor: AppColors.onAppBar,
          title: Text(srTr('cancel_page.title', 'Cancel request')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.isDriver
                        ? srTr(
                            'cancel_page.driver_header',
                            'Need to cancel this request?',
                          )
                        : srTr(
                            'cancel_page.header',
                            'Need to cancel this request?',
                          ),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    srTr('cancel_page.choose_reason', 'Choose a reason'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_canCancel)
                    Text(
                      srTr(
                        'cancel_page.subtitle',
                        'Select a reason and submit your cancellation.',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                        height: 1.4,
                      ),
                    )
                  else
                    Text(
                      srTr(
                        'cancel_page.cannot_cancel',
                        'This request can no longer be cancelled.',
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const SizedBox(height: 14),
                  ..._reasons.map((reason) {
                    final selected = _selectedReasonKey == reason.key &&
                        _customReasonController.text.trim().isEmpty;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        onTap: !_canCancel
                            ? null
                            : () => setState(() {
                                  if (_selectedReasonKey == reason.key) {
                                    _selectedReasonKey = null;
                                  } else {
                                    _selectedReasonKey = reason.key;
                                    _customReasonController.clear();
                                  }
                                }),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primary.withValues(alpha: 0.12)
                                : AppColors.cream,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.hairline,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(reason.icon, size: 18, color: AppColors.muted),
                              const SizedBox(width: 10),
                              Icon(
                                selected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                size: 18,
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.muted,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      srTr(
                                        'cancel_page.reasons.${reason.key}.title',
                                        reason.titleFallback,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      srTr(
                                        'cancel_page.reasons.${reason.key}.subtitle',
                                        reason.subtitleFallback,
                                      ),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: AppColors.muted,
                                        height: 1.35,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _customReasonController,
                    enabled: _canCancel,
                    maxLines: 4,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: srTr(
                        'cancel_page.custom_hint',
                        'Or type a custom reason…',
                      ),
                      filled: true,
                      fillColor: AppColors.cream,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed:
                          _canCancel && !_isSubmitting ? _submit : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryActive,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: Colors.grey.shade300,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              srTr(
                                'cancel_page.submit',
                                'Submit cancellation',
                              ),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
