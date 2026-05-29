import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/providers/rating_providers.dart';
import 'package:food_app/utils/text_sanitizer.dart';

// Color Palette from Logo
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

// ✅ ADDED: Sanitization function for rating inputs
String _sanitizeRatingInput(String input) {
  // Start with basic sanitization
  String sanitized = TextSanitizer.stripUnsupportedEmoji(input)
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
    // Refresh last order data when widget initializes (background loading)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      refreshRatingSection(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lastOrderAsync = ref.watch(lastOrderDataProvider);

    return lastOrderAsync.when(
      data: (lastOrderData) {
        if (lastOrderData == null) {
          return const SizedBox.shrink();
        }

        final orderId = lastOrderData['order_id'] as int? ?? 0;
        final displayId = lastOrderData['display_id']?.toString() ?? '';
        final driverId = lastOrderData['driver_id'] as int? ?? 0;
        final driverName = lastOrderData['name'] as String? ?? '';
        final avatar = lastOrderData['avatar'] as String?;

        // ✅ FIXED: Sanitize driver name from API
        final sanitizedDriverName = _sanitizeDriverName(driverName);

        return _buildModernRatingSection(
          orderId: orderId,
          driverId: driverId,
          displayId: displayId,
          driverName: sanitizedDriverName,
          avatar: avatar,
        );
      },
      loading: () {
        final cachedData = ref.read(lastOrderDataProvider).value;

        if (cachedData != null) {
          final orderId = cachedData['order_id'] as int? ?? 0;
          final displayId = cachedData['display_id']?.toString() ?? '';
          final driverId = cachedData['driver_id'] as int? ?? 0;
          final driverName = cachedData['name'] as String? ?? '';
          final avatar = cachedData['avatar'] as String?;

          // ✅ FIXED: Sanitize driver name from cached data
          final sanitizedDriverName = _sanitizeDriverName(driverName);

          return _buildModernRatingSection(
            orderId: orderId,
            displayId: displayId,
            driverId: driverId,
            driverName: sanitizedDriverName,
            avatar: avatar,
            isLoading: true,
          );
        } else {
          return const SizedBox.shrink();
        }
      },
      error: (error, stack) {
        final cachedData = ref.read(lastOrderDataProvider).value;

        if (cachedData != null) {
          final orderId = cachedData['order_id'] as int? ?? 0;
          final displayId = cachedData['display_id']?.toString() ?? '';
          final driverId = cachedData['driver_id'] as int? ?? 0;
          final driverName = cachedData['name'] as String? ?? '';
          final avatar = cachedData['avatar'] as String?;

          // ✅ FIXED: Sanitize driver name from cached data
          final sanitizedDriverName = _sanitizeDriverName(driverName);

          return _buildModernRatingSection(
            orderId: orderId,
            displayId: displayId,
            driverId: driverId,
            driverName: sanitizedDriverName,
            avatar: avatar,
          );
        } else {
          return const SizedBox.shrink();
        }
      },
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
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                primaryYellow.withOpacity(0.1),
                secondaryRed.withOpacity(0.05),
              ],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        // Avatar with skeleton loading
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [primaryYellow, accentYellow],
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: primaryYellow.withOpacity(0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: isLoading
                                ? Container(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        colors: [
                                          lightGrey,
                                          Colors.grey.shade400,
                                        ],
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.delivery_dining,
                                      size: 28,
                                      color: greyText,
                                    ),
                                  )
                                : CustomNetworkImage(
                                    imageUrl: avatar,
                                    width: 60,
                                    height: 60,
                                    fit: BoxFit.cover,
                                    placeholder: 'avatar',
                                    borderRadius: BorderRadius.circular(30),
                                    errorBuilder: (context, error, stackTrace) {
                                      return Container(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            colors: [
                                              primaryYellow,
                                              accentYellow,
                                            ],
                                          ),
                                        ),
                                        child: Icon(
                                          Icons.delivery_dining,
                                          size: 28,
                                          color: white,
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Title with skeleton loading
                              isLoading
                                  ? Container(
                                      width: 150,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        color: lightGrey,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    )
                                  : Text(
                                      'rating.rate_your_experience'.tr(),
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        color: black,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                              const SizedBox(height: 6),
                              isLoading
                                  ? Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 200,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: lightGrey,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Container(
                                          width: 180,
                                          height: 14,
                                          decoration: BoxDecoration(
                                            color: lightGrey,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                        ),
                                      ],
                                    )
                                  : RichText(
                                      text: TextSpan(
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: greyText,
                                          height: 1.4,
                                        ),
                                        children: [
                                          TextSpan(
                                            text:
                                                'rating.rate_driver_message_prefix'
                                                    .tr(),
                                          ),
                                          TextSpan(
                                            text: driverName,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: secondaryRed,
                                            ),
                                          ),
                                          TextSpan(
                                            text:
                                                'rating.rate_driver_message_suffix'
                                                    .tr(),
                                          ),
                                        ],
                                      ),
                                    ),
                            ],
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: lightGrey, width: 1),
                        boxShadow: [
                          BoxShadow(
                            color: black.withOpacity(0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle,
                                size: 16,
                                color: isLoading ? lightGrey : primaryYellow,
                              ),
                              const SizedBox(width: 6),
                              isLoading
                                  ? Container(
                                      width: 80,
                                      height: 14,
                                      decoration: BoxDecoration(
                                        color: lightGrey,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    )
                                  : Text(
                                      'rating.last_delivery'.tr(),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: black,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          isLoading
                              ? Container(
                                  width: 60,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: lightGrey,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                )
                              : Text(
                                  '${'order.order'.tr()} #$displayId',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: greyText,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),

                          const SizedBox(height: 16),

                          Row(
                            children: [
                              Expanded(
                                child: isLoading
                                    ? Container(
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: lightGrey,
                                          borderRadius: BorderRadius.circular(
                                            25,
                                          ),
                                        ),
                                      )
                                    : _buildSkipButton(orderId),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: isLoading
                                    ? Container(
                                        height: 44,
                                        decoration: BoxDecoration(
                                          color: lightGrey,
                                          borderRadius: BorderRadius.circular(
                                            25,
                                          ),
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
                  ],
                ),
              ),

              // Loading overlay
              if (isLoading)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: white.withOpacity(0.8),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Center(
                      child: CircularProgressIndicator.adaptive(
                        valueColor: AlwaysStoppedAnimation(secondaryRed),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSkipButton(int orderId) {
    return OutlinedButton(
      onPressed: () => _skipRating(orderId),
      style: OutlinedButton.styleFrom(
        foregroundColor: greyText,
        backgroundColor: white,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
        side: BorderSide(color: lightGrey, width: 1.5),
      ),
      child: Text(
        'rating.skip'.tr(),
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          color: greyText,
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
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [secondaryRed, secondaryRed]),
        borderRadius: BorderRadius.circular(25),
        boxShadow: [
          BoxShadow(
            color: Color(0xFFC63232).withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showBottomSheetRatingDialog(
            orderId: orderId,
            driverId: driverId,
            driverName: driverName,
            avatar: avatar,
            displayId: displayId,
          ),
          borderRadius: BorderRadius.circular(25),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.star_rounded, size: 18, color: white),
                      const SizedBox(width: 6),
                      Text(
                        'rating.rate_now'.tr(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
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
                decoration: BoxDecoration(
                  color: white,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(24),
                    topRight: Radius.circular(24),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: black.withOpacity(0.1),
                      blurRadius: 20,
                      offset: const Offset(0, -4),
                    ),
                  ],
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

                        // Header with order display ID
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [primaryYellow, accentYellow],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 50,
                                    height: 50,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: white,
                                        width: 2,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: black.withOpacity(0.1),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: ClipOval(
                                      child: CustomNetworkImage(
                                        imageUrl: avatar,
                                        width: 50,
                                        height: 50,
                                        fit: BoxFit.cover,
                                        placeholder: 'avatar',
                                        borderRadius: BorderRadius.circular(25),
                                        errorBuilder:
                                            (context, error, stackTrace) {
                                              return Container(
                                                decoration: const BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: white,
                                                ),
                                                child: Icon(
                                                  Icons.delivery_dining,
                                                  size: 24,
                                                  color: primaryYellow,
                                                ),
                                              );
                                            },
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'rating.rate_driver'.tr(),
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: white,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          driverName,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: white.withOpacity(0.9),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              // Show display ID
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: white.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${'order.order'.tr()} #$displayId',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        Text(
                          'rating.how_was_delivery'.tr(),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: black,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: 20),

                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: greyBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: lightGrey),
                          ),
                          child: Column(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: primaryYellow.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  '${rating} ${'rating.stars'.tr()}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: primaryYellow,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),

                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(5, (index) {
                                  return GestureDetector(
                                    onTap: () {
                                      setDialogState(() {
                                        rating = index + 1;
                                      });
                                    },
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      child: Icon(
                                        index < rating
                                            ? Icons.star_rounded
                                            : Icons.star_border_rounded,
                                        color: primaryYellow,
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
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: greyText,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      'rating.excellent'.tr(),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: greyText,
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

                        Row(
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

                        const SizedBox(height: 16),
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
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [secondaryRed, secondaryRed]),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: secondaryRed.withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _submitRating(
            orderId: orderId,
            driverId: driverId,
            rating: rating,
            comment: comment,
          ),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: Text(
                'rating.submit_rating'.tr(),
                style: const TextStyle(
                  color: white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ),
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
