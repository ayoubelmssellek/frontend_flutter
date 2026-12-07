import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/providers/rating_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/system_inset.dart';
import 'package:food_app/widgets/home_page/api_section_width_reveal.dart';


// ✅ ADDED: Sanitization function for rating inputs
String _sanitizeRatingInput(String input) {
  // Start with basic sanitization
  String sanitized = input
      .replaceAll(RegExp(r'[<>%;&()+]'), '')
      .replaceAll('"', '')
      .replaceAll('{{', '')
      .replaceAll('script', '')
      .replaceAll('javascript:', '')
      .replaceAll('onerror', '')
      .replaceAll('onload', '')
      .replaceAll('}}', '')
      .replaceAll("'", '')
      .trim();

  // ✅ ADD SQL injection patterns protection
  final sqlPatterns = [
    RegExp(r'\bSELECT\s+\*', caseSensitive: false),
    RegExp(r'\bINSERT\s+INTO', caseSensitive: false),
    RegExp(r'\bUPDATE\s+\w+\s+SET', caseSensitive: false),
    RegExp(r'\bDELETE\s+FROM', caseSensitive: false),
    RegExp(r'\bDROP\s+TABLE', caseSensitive: false),
    RegExp(r'\bUNION\s+SELECT', caseSensitive: false),
    RegExp(r'OR\s+1\s*=\s*1', caseSensitive: false),
  ];

  for (final pattern in sqlPatterns) {
    sanitized = sanitized.replaceAll(pattern, '');
  }

  return sanitized.trim();
}

// ✅ ADDED: Validate and sanitize rating comment
String _sanitizeAndValidateComment(String comment) {
  if (comment.isEmpty) return '';

  final sanitized = _sanitizeRatingInput(comment);

  // Limit comment length (you already have maxLength: 200 in UI)
  if (sanitized.length > 500) {
    return sanitized.substring(0, 500);
  }

  return sanitized;
}

// ✅ ADDED: Validate driver name from API response
String _sanitizeDriverName(String? name) {
  if (name == null || name.isEmpty) return 'Unknown Driver';

  return _sanitizeRatingInput(name);
}

class RatingSection extends ConsumerStatefulWidget {
  const RatingSection({super.key});

  @override
  ConsumerState<RatingSection> createState() => _RatingSectionState();
}

class _RatingSectionState extends ConsumerState<RatingSection> {
  // ✅ ADDED: Controller for comment input with sanitization
  final TextEditingController _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // lastOrderDataProvider loads on first watch — no extra invalidate/refetch.
  }

  @override
  Widget build(BuildContext context) {
    final lastOrderAsync = ref.watch(lastOrderDataProvider);

    Map<String, dynamic>? data;
    var isLoading = false;

    lastOrderAsync.when(
      data: (lastOrderData) {
        data = lastOrderData;
      },
      loading: () {
        data = ref.read(lastOrderDataProvider).value;
        isLoading = data != null;
      },
      error: (_, __) {
        data = ref.read(lastOrderDataProvider).value;
      },
    );

    final hasContent = data != null;
    Widget child = const SizedBox.shrink();
    if (hasContent) {
      final lastOrderData = data!;
      final orderId = lastOrderData['order_id'] as int? ?? 0;
      final displayId = lastOrderData['display_id']?.toString() ?? '';
      final driverId = lastOrderData['driver_id'] as int? ?? 0;
      final driverName = lastOrderData['name'] as String? ?? '';
      final avatar = lastOrderData['avatar'] as String?;
      final sanitizedDriverName = _sanitizeDriverName(driverName);
      child = _buildModernRatingSection(
        orderId: orderId,
        driverId: driverId,
        displayId: displayId,
        driverName: sanitizedDriverName,
        avatar: avatar,
        isLoading: isLoading,
      );
    }

    return ApiSectionWidthReveal(
      visible: hasContent,
      child: child,
    );
  }

  Widget _buildModernRatingSection({
    required int orderId,
    required int driverId,
    required String displayId,
    required String driverName,
    required String? avatar,
    bool isLoading = false,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.hairline),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.cream,
                        border: Border.all(color: AppColors.hairline),
                      ),
                      child: ClipOval(
                        child: isLoading
                            ? Icon(
                                Icons.delivery_dining,
                                size: 24,
                                color: greyText,
                              )
                            : CustomNetworkImage(
                                imageUrl: avatar,
                                width: 52,
                                height: 52,
                                fit: BoxFit.cover,
                                placeholder: 'avatar',
                                borderRadius: BorderRadius.circular(26),
                                errorBuilder: (context, error, stackTrace) {
                                  return Container(
                                    color: AppColors.cream,
                                    child: const Icon(
                                      Icons.delivery_dining,
                                      size: 24,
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
                          isLoading
                              ? Container(
                                  width: 160,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: lightGrey,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                )
                              : Text(
                                  'rating.rate_your_experience'.tr(),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.ink,
                                    letterSpacing: -0.2,
                                    height: 1.2,
                                  ),
                                ),
                          const SizedBox(height: 4),
                          isLoading
                              ? Container(
                                  width: 120,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: lightGrey,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                )
                              : Text(
                                  driverName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.body,
                                  ),
                                ),
                          if (!isLoading) ...[
                            const SizedBox(height: 2),
                            Text(
                              '${'order.order'.tr()} #$displayId',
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
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: isLoading
                          ? Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: lightGrey,
                                borderRadius: BorderRadius.circular(12),
                              ),
                            )
                          : _buildSkipButton(orderId),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: isLoading
                          ? Container(
                              height: 44,
                              decoration: BoxDecoration(
                                color: lightGrey,
                                borderRadius: BorderRadius.circular(12),
                              ),
                            )
                          : _buildRateButton(
                              orderId,
                              driverId,
                              driverName,
                              avatar,
                              displayId,
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (isLoading)
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: CircularProgressIndicator.adaptive(
                    valueColor: AlwaysStoppedAnimation(AppColors.primary),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSkipButton(int orderId) {
    return OutlinedButton(
      onPressed: () => _skipRating(orderId),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.muted,
        backgroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: const BorderSide(color: AppColors.hairline),
      ),
      child: Text(
        'rating.skip'.tr(),
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          color: AppColors.muted,
        ),
      ),
    );
  }

  Widget _buildRateButton(
    int orderId,
    int driverId,
    String driverName,
    String? avatar,
    String displayId,
  ) {
    return FilledButton.icon(
      onPressed: () => _showBottomSheetRatingDialog(
        orderId: orderId,
        driverId: driverId,
        driverName: driverName,
        avatar: avatar,
        displayId: displayId,
      ),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: const Icon(Icons.star_rounded, size: 18),
      label: Text(
        'rating.rate_now'.tr(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    );
  }

  void _showBottomSheetRatingDialog({
    required int orderId,
    required int driverId,
    required String driverName,
    required String? avatar,
    required String displayId,
  }) {
    int rating = 5;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: StatefulBuilder(
            builder: (context, setDialogState) {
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
                        // Drag Handle
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: lightGrey,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Header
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
                                  border: Border.all(
                                    color: AppColors.hairline,
                                  ),
                                ),
                                child: ClipOval(
                                  child: CustomNetworkImage(
                                    imageUrl: avatar,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    placeholder: 'avatar',
                                    borderRadius: BorderRadius.circular(24),
                                    errorBuilder:
                                        (context, error, stackTrace) {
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
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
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
                                      driverName,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        color: AppColors.body,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${'order.order'.tr()} #$displayId',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.muted,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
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
                                '$rating ${'rating.stars'.tr()}',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.ink,
                                ),
                              ),
                              const SizedBox(height: 14),

                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Column(
                                  children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(5, (index) {
                                  return GestureDetector(
                                    onTap: () {
                                      setDialogState(() {
                                        rating = index + 1;
                                      });
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: Icon(
                                        index < rating
                                            ? Icons.star_rounded
                                            : Icons.star_border_rounded,
                                        color: index < rating
                                            ? const Color(0xFFE5A00D)
                                            : AppColors.mutedSoft,
                                        size: 40,
                                      ),
                                    ),
                                  );
                                }),
                              ),
                              const SizedBox(height: 8),

                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'rating.poor'.tr(),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.muted,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      'rating.excellent'.tr(),
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppColors.muted,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'rating.comment_optional'.tr(),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: black,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              decoration: BoxDecoration(
                                color: greyBg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: lightGrey),
                              ),
                              child: TextField(
                                controller: _commentController,
                                decoration: InputDecoration(
                                  hintText: 'rating.comment_hint'.tr(),
                                  hintStyle: TextStyle(color: greyText),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.all(16),
                                ),
                                maxLines: 3,
                                maxLength: 200,
                                style: const TextStyle(fontSize: 14),
                                // ✅ ADDED: Input sanitization on change
                                onChanged: (value) {
                                  // Real-time sanitization
                                  final sanitized = _sanitizeRatingInput(value);
                                  if (value != sanitized) {
                                    _commentController.text = sanitized;
                                    _commentController
                                        .selection = TextSelection.fromPosition(
                                      TextPosition(offset: sanitized.length),
                                    );
                                  }
                                },
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 24),

                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Row(
                          children: [
                            Expanded(child: _buildCancelButton(context)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildSubmitButton(
                                orderId: orderId,
                                driverId: driverId,
                                rating: rating,
                                comment: _commentController.text,
                              ),
                            ),
                          ],
                        ),
                        ),

                        SizedBox(height: 16 + systemNavInset(context)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    ).then((_) {
      // ✅ FIXED: Clear comment controller when dialog closes
      _commentController.clear();
    });
  }

  Widget _buildCancelButton(BuildContext context) {
    return OutlinedButton(
      onPressed: () => Navigator.pop(context),
      style: OutlinedButton.styleFrom(
        foregroundColor: greyText,
        backgroundColor: white,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        side: BorderSide(color: lightGrey, width: 1.5),
      ),
      child: Text(
        'common.cancel'.tr(),
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildSubmitButton({
    required int orderId,
    required int driverId,
    required int rating,
    required String comment,
  }) {
    return FilledButton(
      onPressed: () => _submitRating(
        orderId: orderId,
        driverId: driverId,
        rating: rating,
        comment: comment,
      ),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(
        'rating.submit_rating'.tr(),
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 14,
        ),
      ),
    );
  }

  Future<void> _submitRating({
    required int orderId,
    required int driverId,
    required int rating,
    required String comment,
  }) async {
    try {
      // ✅ FIXED: Sanitize comment before sending to API
      final sanitizedComment = _sanitizeAndValidateComment(comment);
      final finalComment = sanitizedComment.isNotEmpty
          ? sanitizedComment
          : null;

      // ✅ FIXED: Validate rating value (should be 1-5)
      if (rating < 1 || rating > 5) {
        if (mounted) {
          MessageHandler.showMessage(context, 'rating.error_invalid_rating');
        }
        return;
      }

      final result = await ref.read(
        rateDriverOrOwnerProvider(
          RateParams(
            driverId: driverId,
            orderId: orderId,
            rating: rating,
            comment: finalComment,
          ),
        ).future,
      );

      if (result['success'] == true) {
        markOrderAsRated(ref, orderId);

        if (mounted) {
          Navigator.pop(context);
        }
      } else {
        if (mounted) {
          Navigator.pop(context);
          MessageHandler.showMessageFromResponse(context, result);
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        if (e is DioException) {
          final errorKey = ErrorMapper.handleDioError(e);
          MessageHandler.showMessage(context, errorKey);
        } else {
          final errorKey = ErrorMapper.handleGenericError(e);
          MessageHandler.showMessage(context, errorKey);
        }
      }
    }
  }

  Future<void> _skipRating(int orderId) async {
    try {
      final result = await ref.read(markOrderAsSkippedProvider(orderId).future);

      if (result['success'] == true) {
        markOrderAsSkipped(ref, orderId);
      } else {
        if (mounted) {
          MessageHandler.showMessageFromResponse(context, result);
        }
      }
    } catch (e) {
      if (mounted) {
        if (e is DioException) {
          final errorKey = ErrorMapper.handleDioError(e);
          MessageHandler.showMessage(context, errorKey);
        } else {
          final errorKey = ErrorMapper.handleGenericError(e);
          MessageHandler.showMessage(context, errorKey);
        }
      }
    }
  }
}
