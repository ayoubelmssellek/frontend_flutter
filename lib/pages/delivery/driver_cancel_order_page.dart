import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/models/order_model.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/theme/app_colors.dart';

class _DriverCancelReasonOption {
  final String key;
  final String apiValue;
  final IconData icon;

  const _DriverCancelReasonOption({
    required this.key,
    required this.apiValue,
    required this.icon,
  });
}

class DriverCancelOrderPage extends ConsumerStatefulWidget {
  final Order order;

  const DriverCancelOrderPage({super.key, required this.order});

  @override
  ConsumerState<DriverCancelOrderPage> createState() =>
      _DriverCancelOrderPageState();
}

class _DriverCancelOrderPageState extends ConsumerState<DriverCancelOrderPage> {
  final TextEditingController _customReasonController = TextEditingController();

  final List<_DriverCancelReasonOption> _reasons = const [
    _DriverCancelReasonOption(
      key: 'customer_unreachable',
      apiValue: 'Customer not reachable',
      icon: Icons.phone_disabled_outlined,
    ),
    _DriverCancelReasonOption(
      key: 'vehicle_issue',
      apiValue: 'Vehicle issue',
      icon: Icons.build_circle_outlined,
    ),
    _DriverCancelReasonOption(
      key: 'unsafe_route',
      apiValue: 'Route blocked / unsafe',
      icon: Icons.warning_amber_rounded,
    ),
    _DriverCancelReasonOption(
      key: 'pickup_failed',
      apiValue: 'Unable to complete pickup',
      icon: Icons.store_mall_directory_outlined,
    ),
    _DriverCancelReasonOption(
      key: 'emergency',
      apiValue: 'Emergency',
      icon: Icons.local_hospital_outlined,
    ),
  ];

  String? _selectedReasonKey;
  bool _isSubmitting = false;

  @override
  void dispose() {
    _customReasonController.dispose();
    super.dispose();
  }

  bool get _canCancel => widget.order.status == OrderStatus.accepted;

  Future<void> _submitCancellation() async {
    if (!_canCancel) {
      MessageHandler.showMessage(context, 'driver_cancel_page.only_accepted');
      return;
    }

    final custom = _customReasonController.text.trim();
    if (custom.isEmpty && _selectedReasonKey == null) {
      MessageHandler.showMessage(context, 'driver_cancel_page.select_reason');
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
        : (selectedReason?.apiValue ?? '');

    setState(() => _isSubmitting = true);

    try {
      final orderRepo = ref.read(orderRepositoryProvider);
      final result = await orderRepo.cancelOrder(widget.order.id, reason);

      if (!mounted) return;

      if (result['success'] == true) {
        MessageHandler.showMessage(context, 'driver_cancel_page.success');
        Navigator.pop(context, true);
        return;
      }

      final errorKey = ErrorMapper.extractMessageKey(result);
      MessageHandler.showMessage(
        context,
        errorKey ?? 'driver_cancel_page.failed',
      );
    } catch (e) {
      if (!mounted) return;
      if (e is DioException) {
        final errorKey = ErrorMapper.handleDioError(e);
        MessageHandler.showMessage(context, errorKey);
      } else {
        final errorKey = ErrorMapper.handleGenericError(e);
        MessageHandler.showMessage(context, errorKey);
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryYellow, accentYellow],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'driver_cancel_page.title'.tr(),
          style: const TextStyle(
            color: Colors.black,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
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
                  'driver_cancel_page.header'.tr(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'driver_cancel_page.order_label'.tr(
                    namedArgs: {'id': widget.order.displayId.toString()},
                  ),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey,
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
                  'driver_cancel_page.reason_title'.tr(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _canCancel
                      ? 'driver_cancel_page.reason_subtitle'.tr()
                      : 'driver_cancel_page.only_accepted'.tr(),
                  style: TextStyle(
                    fontSize: 13,
                    color: _canCancel ? Colors.grey : AppColors.primary,
                    height: 1.4,
                    fontWeight: _canCancel ? FontWeight.w500 : FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                ..._reasons.map(
                  (reason) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: _canCancel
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
                              ? const Color(0x33CFC000)
                              : const Color(0xFFF4F5F7),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color:
                                _selectedReasonKey == reason.key &&
                                    _customReasonController.text.trim().isEmpty
                                ? AppColors.primary
                                : const Color(0xFFE5E7EB),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                reason.icon,
                                size: 17,
                                color: Colors.black54,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'driver_cancel_page.reasons.${reason.key}'.tr(),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black,
                                ),
                              ),
                            ),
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
                                  ? AppColors.primary
                                  : Colors.grey,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _customReasonController,
                  enabled: _canCancel,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'driver_cancel_page.custom_reason_hint'.tr(),
                    hintStyle: const TextStyle(fontSize: 13),
                    filled: true,
                    fillColor: const Color(0xFFF4F5F7),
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
                    onPressed: _canCancel && !_isSubmitting
                        ? _submitCancellation
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE53935),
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
                            'driver_cancel_page.submit'.tr(),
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
