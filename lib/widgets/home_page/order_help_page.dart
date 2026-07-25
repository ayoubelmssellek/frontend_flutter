import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/providers/order_providers.dart';
import 'order_theme.dart';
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

class OrderHelpPage extends ConsumerStatefulWidget {
  final ClientOrder order;

  const OrderHelpPage({super.key, required this.order});

  @override
  ConsumerState<OrderHelpPage> createState() => _OrderHelpPageState();
}

class _OrderHelpPageState extends ConsumerState<OrderHelpPage> {
  final TextEditingController _customReasonController = TextEditingController();

  final List<_CancelReasonOption> _reasons = const [
    _CancelReasonOption(
      key: 'delay',
      titleFallback: 'Changed my mind',
      subtitleFallback: 'I no longer want to continue with this order.',
      apiValue: 'Changed my mind',
      icon: Icons.schedule_rounded,
    ),
    _CancelReasonOption(
      key: 'change_location',
      titleFallback: 'Need to change location',
      subtitleFallback: 'Delivery address is incorrect or needs an update.',
      apiValue: 'Need to change location',
      icon: Icons.location_on_outlined,
    ),
    _CancelReasonOption(
      key: 'items_not_suitable',
      titleFallback: 'Items not suitable',
      subtitleFallback: 'I need different products or quantities.',
      apiValue: 'Items not suitable',
      icon: Icons.fastfood_outlined,
    ),
    _CancelReasonOption(
      key: 'by_mistake',
      titleFallback: 'Placed by mistake',
      subtitleFallback: 'This order was submitted unintentionally.',
      apiValue: 'Placed by mistake',
      icon: Icons.error_outline_rounded,
    ),
    _CancelReasonOption(
      key: 'cost_issue',
      titleFallback: 'Cost issue',
      subtitleFallback: 'The final price is higher than expected.',
      apiValue: 'Cost issue',
      icon: Icons.payments_outlined,
    ),
  ];

  String? _selectedReasonKey;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _customReasonController.dispose();
    super.dispose();
  }

  String _cannotCancelMessage() {
    if (widget.order.status == OrderStatus.accepted) {
      return orderTr(
        'order.help_page.not_pending_accepted',
        'This order is already accepted and can no longer be cancelled.',
      );
    }

    return orderTr(
      'order.help_page.not_pending',
      'This order can no longer be cancelled.',
    );
  }

  Future<void> _submitCancellation() async {
    if (widget.order.status != OrderStatus.pending) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_cannotCancelMessage()),
          backgroundColor: AppColors.primary,
        ),
      );
      return;
    }

    final custom = _customReasonController.text.trim();
    if (custom.isEmpty && _selectedReasonKey == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            orderTr(
              'order.help_page.select_reason',
              'Please select a cancellation reason or write your own.',
            ),
          ),
          backgroundColor: AppColors.primary,
        ),
      );
      return;
    }

    final selectedReason = _selectedReasonKey == null
        ? null
        : _reasons.firstWhere(
            (r) => r.key == _selectedReasonKey,
            orElse: () => _reasons.first,
          );
    final reason = custom.isNotEmpty
        ? custom
        : (selectedReason?.apiValue ?? custom);

    setState(() => _isSubmitting = true);

    try {
      final orderRepo = ref.read(orderRepositoryProvider);
      final result = await orderRepo.cancelOrder(widget.order.id, reason);

      if (!mounted) return;

      if (result['success'] == true) {
        final clientId = ref.read(clientIdProvider);
        if (clientId != 0) {
          await ref
              .read(clientOrdersProvider.notifier)
              .refreshClientOrders(clientId);
        }

        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              orderTr(
                'order.cancelled_success',
                'Order cancelled successfully',
              ),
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
            orderTr(
              'order.help_page.cancel_failed',
              'Unable to cancel order now. Please try again.',
            ),
          ),
          backgroundColor: AppColors.primary,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            orderTr(
              'order.help_page.cancel_error',
              'Something went wrong while cancelling the order.',
            ),
          ),
          backgroundColor: AppColors.primary,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canCancel = widget.order.status == OrderStatus.pending;

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryYellow, accentYellow],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, color: black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          orderTr('order.help_page.title', 'Order Help'),
          style: const TextStyle(
            color: black,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  orderTr(
                    'order.help_page.header',
                    'Need help with this order?',
                  ),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: black,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${orderTr('order.order', 'Order')} #${widget.order.displayOrderId}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: greyText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  orderTr('order.cancel_order', 'Cancel Order'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: black,
                  ),
                ),
                const SizedBox(height: 8),
                if (canCancel)
                  Text(
                    orderTr(
                      'order.help_page.subtitle_pending',
                      'Choose a reason and submit your cancellation request.',
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      color: greyText,
                      height: 1.4,
                    ),
                  ),
                if (!canCancel) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.primary.withOpacity(0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline,
                          size: 16,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _cannotCancelMessage(),
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                ..._reasons.map(
                  (reason) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: canCancel
                          ? () => setState(() {
                              if (_selectedReasonKey == reason.key) {
                                _selectedReasonKey = null;
                              } else {
                                _selectedReasonKey = reason.key;
                                _customReasonController.clear();
                              }
                            })
                          : null,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color:
                              _selectedReasonKey == reason.key &&
                                  _customReasonController.text.trim().isEmpty
                              ? primaryYellow.withOpacity(0.12)
                              : greyBg,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                _selectedReasonKey == reason.key &&
                                    _customReasonController.text.trim().isEmpty
                                ? primaryYellow
                                : lightGrey,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                reason.icon,
                                size: 16,
                                color: greyText,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Icon(
                              _selectedReasonKey == reason.key &&
                                      _customReasonController.text
                                          .trim()
                                          .isEmpty
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              size: 18,
                              color:
                                  _selectedReasonKey == reason.key &&
                                      _customReasonController.text
                                          .trim()
                                          .isEmpty
                                  ? primaryYellow
                                  : greyText,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    orderTr(
                                      'order.help_page.reasons.${reason.key}.title',
                                      reason.titleFallback,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: black,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    orderTr(
                                      'order.help_page.reasons.${reason.key}.subtitle',
                                      reason.subtitleFallback,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: greyText,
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
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: greyBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, size: 16, color: greyText),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          orderTr(
                            'order.help_page.tip',
                            'Tip: Add a custom reason for faster support handling.',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            color: greyText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _customReasonController,
                  enabled: canCancel,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: orderTr(
                      'order.custom_reason_hint',
                      'Or type a custom reason...',
                    ),
                    hintStyle: const TextStyle(fontSize: 13),
                    filled: true,
                    fillColor: white,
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
                    onPressed: canCancel && !_isSubmitting
                        ? _submitCancellation
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondaryRed,
                      foregroundColor: white,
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
                              color: white,
                            ),
                          )
                        : Text(
                            canCancel
                                ? orderTr(
                                    'order.help_page.submit',
                                    'Submit Cancellation',
                                  )
                                : orderTr(
                                    'order.help_page.submit_disabled',
                                    'Cancellation unavailable',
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
    );
  }
}
