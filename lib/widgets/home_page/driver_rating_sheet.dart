import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/providers/rating_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/system_inset.dart';

/// Same rating UX as the home order card — stars + optional comment.
class DriverRatingBottomSheet {
  DriverRatingBottomSheet._();

  /// Returns `true` if the client submitted a rating.
  static Future<bool> show({
    required BuildContext context,
    required WidgetRef ref,
    required int driverId,
    required String driverName,
    String? avatar,
    int? orderId,
    String? referenceLabel,
  }) async {
    if (driverId <= 0) return false;

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: _DriverRatingSheetBody(
            ref: ref,
            driverId: driverId,
            driverName: driverName,
            avatar: avatar,
            orderId: orderId,
            referenceLabel: referenceLabel,
          ),
        );
      },
    );

    return result == true;
  }
}

class _DriverRatingSheetBody extends StatefulWidget {
  const _DriverRatingSheetBody({
    required this.ref,
    required this.driverId,
    required this.driverName,
    required this.avatar,
    required this.orderId,
    required this.referenceLabel,
  });

  final WidgetRef ref;
  final int driverId;
  final String driverName;
  final String? avatar;
  final int? orderId;
  final String? referenceLabel;

  @override
  State<_DriverRatingSheetBody> createState() => _DriverRatingSheetBodyState();
}

class _DriverRatingSheetBodyState extends State<_DriverRatingSheetBody> {
  final TextEditingController _commentController = TextEditingController();
  int _rating = 5;
  bool _submitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  String _sanitize(String input) {
    var sanitized = input
        .replaceAll(RegExp(r'[<>%;&()+]'), '')
        .replaceAll('"', '')
        .replaceAll("'", '')
        .trim();
    if (sanitized.length > 200) {
      sanitized = sanitized.substring(0, 200);
    }
    return sanitized;
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_rating < 1 || _rating > 5) {
      MessageHandler.showMessage(context, 'rating.error_invalid_rating');
      return;
    }

    setState(() => _submitting = true);
    final comment = _sanitize(_commentController.text);
    try {
      final result = await widget.ref.read(
        rateDriverOrOwnerProvider(
          RateParams(
            driverId: widget.driverId,
            orderId: widget.orderId,
            rating: _rating,
            comment: comment.isEmpty ? null : comment,
          ),
        ).future,
      );

      if (!mounted) return;
      if (result['success'] == true) {
        if (widget.orderId != null && widget.orderId! > 0) {
          markOrderAsRated(widget.ref, widget.orderId!);
        }
        Navigator.pop(context, true);
      } else {
        setState(() => _submitting = false);
        MessageHandler.showMessageFromResponse(context, result);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      final key = e is DioException
          ? ErrorMapper.handleDioError(e)
          : ErrorMapper.handleGenericError(e);
      MessageHandler.showMessage(context, key);
    }
  }

  Future<void> _skip() async {
    if (_submitting) return;
    final orderId = widget.orderId;
    if (orderId != null && orderId > 0) {
      setState(() => _submitting = true);
      try {
        final result =
            await widget.ref.read(markOrderAsSkippedProvider(orderId).future);
        if (result['success'] == true) {
          markOrderAsSkipped(widget.ref, orderId);
        }
      } catch (_) {
        // Still close — client chose to skip.
      }
    }
    if (mounted) Navigator.pop(context, false);
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.driverName.trim().isEmpty
        ? 'Driver'
        : widget.driverName.trim();

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.hairline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.hairline),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.hairline),
                      ),
                      child: ClipOval(
                        child: CustomNetworkImage(
                          imageUrl: widget.avatar,
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          placeholder: 'avatar',
                          borderRadius: BorderRadius.circular(24),
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: Colors.white,
                              child: const Icon(
                                Icons.delivery_dining,
                                size: 22,
                                color: AppColors.muted,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'rating.rate_driver'.tr(),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.body,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (widget.referenceLabel != null &&
                              widget.referenceLabel!.trim().isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.referenceLabel!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'rating.how_was_delivery'.tr(),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.cream,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.hairline),
                ),
                child: Column(
                  children: [
                    Text(
                      '$_rating ${'rating.stars'.tr()}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Stars stay left-to-right in Arabic. A normal Row flips,
                    // so "excellent" was sitting on the left and "poor" on the right.
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(5, (index) {
                              return GestureDetector(
                                onTap: _submitting
                                    ? null
                                    : () => setState(() => _rating = index + 1),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: Icon(
                                    index < _rating
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    color: index < _rating
                                        ? const Color(0xFFE5A00D)
                                        : AppColors.mutedSoft,
                                    size: 40,
                                  ),
                                ),
                              );
                            }),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'rating.poor'.tr(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                              Text(
                                'rating.excellent'.tr(),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'rating.comment_optional'.tr(),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _commentController,
                enabled: !_submitting,
                maxLines: 3,
                maxLength: 200,
                decoration: InputDecoration(
                  hintText: 'rating.comment_hint'.tr(),
                  filled: true,
                  fillColor: AppColors.cream,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.hairline),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.hairline),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting ? null : _skip,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.muted,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        side: const BorderSide(color: AppColors.hairline),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'common.cancel'.tr(),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submitting ? null : _submit,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'rating.submit_rating'.tr(),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
              ),
              SizedBox(height: 12 + systemNavInset(context)),
            ],
          ),
        ),
      ),
    );
  }
}
