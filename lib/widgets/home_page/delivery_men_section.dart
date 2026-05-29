import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/delivery_driver_model.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/utils/text_sanitizer.dart';
import 'package:food_app/widgets/home_page/image_viewer_dialog.dart';
import 'delivery_man_card.dart';

// Color Palette from Home Page
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class DeliveryMenSection extends ConsumerStatefulWidget {
  const DeliveryMenSection({super.key});

  @override
  ConsumerState<DeliveryMenSection> createState() => _DeliveryMenSectionState();
}

class _DeliveryMenSectionState extends ConsumerState<DeliveryMenSection> {
  @override
  void initState() {
    super.initState();
    // Drivers are auto-loaded by the provider
  }

  // Public refresh method
  Future<void> refresh() async {
    await ref.read(deliveryDriversProvider.notifier).refreshDeliveryDrivers();
  }

  void _onDriverTap(DeliveryDriver driver, BuildContext context) {
    _showDriverDetails(driver, context);
  }

  void _showFullImage(BuildContext context, String imageUrl, String name) {
    showDialog(
      context: context,
      builder: (context) => ImageViewerDialog(imageUrl: imageUrl, title: name),
    );
  }

  void _showDriverDetails(DeliveryDriver driver, BuildContext context) {
    final driverId = driver.id;
    if (driverId != null && driverId > 0) {
      ref.read(driverCommentsProvider(driverId).future);
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Consumer(
        builder: (sheetContext, sheetRef, _) =>
            _buildDriverDetailsSheet(driver, sheetRef),
      ),
    );
  }

  Widget _buildDriverDetailsSheet(DeliveryDriver driver, WidgetRef sheetRef) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.8,
      decoration: const BoxDecoration(
        color: white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  primaryYellow.withOpacity(0.1),
                  accentYellow.withOpacity(0.1),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(24),
                topRight: Radius.circular(24),
              ),
            ),
            child: Row(
              children: [
                // Driver Avatar with tap to view full image
                GestureDetector(
                  onTap: () {
                    Navigator.pop(context); // Close bottom sheet first
                    _showFullImage(
                      context,
                      driver.avatar ?? '',
                      driver.name ?? _tr('delivery_man_card.driver', 'سائق'),
                    );
                  },
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: primaryYellow, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: black.withOpacity(0.1),
                          blurRadius: 6,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        ClipOval(
                          child: CustomNetworkImage(
                            imageUrl: driver.avatar,
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            placeholder: 'avatar',
                          ),
                        ),
                        // Zoom icon overlay
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: primaryYellow,
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: black.withOpacity(0.1),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.zoom_out_map,
                              size: 12,
                              color: primaryYellow,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        driver.name ??
                            _tr(
                              'delivery_man_card.unknown_driver',
                              'سائق غير معروف',
                            ),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: black,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: primaryYellow,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Icon(
                              Icons.star,
                              size: 14,
                              color: white,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            (driver.rating ?? 0.0).toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: black,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _tr(
                              'delivery_man_card.reviews_count',
                              '(${driver.reviewsCount ?? 0} تقييم)',
                            ).replaceAll(
                              '{count}',
                              (driver.reviewsCount ?? 0).toString(),
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              color: greyText,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.local_shipping,
                            size: 14,
                            color: primaryYellow,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _tr(
                              'delivery_man_card.deliveries_this_month',
                              '${driver.totalDeliveries ?? 0} توصيلة هذا الأسبوع',
                            ).replaceAll(
                              '{count}',
                              (driver.totalDeliveries ?? 0).toString(),
                            ),
                            style: const TextStyle(
                              fontSize: 14,
                              color: greyText,
                              fontWeight: FontWeight.w500,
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

          Expanded(
            child: DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: lightGrey, width: 1),
                      ),
                    ),
                    child: TabBar(
                      labelColor: secondaryRed,
                      unselectedLabelColor: greyText,
                      indicatorColor: secondaryRed,
                      indicatorWeight: 3,
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                      tabs: [
                        Tab(
                          text: _tr(
                            'delivery_men_section.ratings_reviews',
                            'التقييمات والمراجعات',
                          ),
                        ),
                        Tab(
                          text: _tr(
                            'delivery_men_section.delivery_stats',
                            'إحصائيات التوصيل',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _buildRatingsTab(driver, sheetRef),
                        _buildStatsTab(driver),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingsTab(DeliveryDriver driver, WidgetRef sheetRef) {
    final driverId = driver.id;
    if (driverId == null || driverId <= 0) {
      return _buildNoReviewsState();
    }

    final commentsAsync = sheetRef.watch(driverCommentsProvider(driverId));

    return commentsAsync.when(
      // While loading: show list-data % bars instantly + comment skeletons below
      loading: () {
        final fallbackBreakdown = _normalizeRatingBreakdown(
          driver.reviewsSummary?['rating_breakdown'],
        );
        final fallbackRating =
            _parseDouble(driver.reviewsSummary?['average_rating']) ??
            driver.rating ??
            0.0;
        final fallbackReviews =
            _parseInt(driver.reviewsSummary?['total_reviews']) ??
            driver.reviewsCount ??
            0;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildRatingSummaryCard(
              averageRating: fallbackRating,
              totalReviews: fallbackReviews,
              breakdown: fallbackBreakdown,
            ),
            const SizedBox(height: 14),
            ...List.generate(3, (_) => _buildCommentSkeletonCard()),
          ],
        );
      },
      error: (_, __) => _buildCommentsErrorState(driverId, sheetRef),
      // When data arrives: show accurate % bars + comments all from comments endpoint
      data: (result) {
        if (result['success'] != true) {
          return _buildCommentsErrorState(driverId, sheetRef);
        }

        final comments = (result['comments'] is List)
            ? List<Map<String, dynamic>>.from(
                (result['comments'] as List).whereType<Map<String, dynamic>>(),
              )
            : <Map<String, dynamic>>[];

        final breakdown = _normalizeRatingBreakdown(result['rating_breakdown']);
        final avgRating =
            _parseDouble(result['avg_rating']) ?? driver.rating ?? 0.0;
        final totalReviews =
            _parseInt(result['total_reviews']) ?? driver.reviewsCount ?? 0;

        if (totalReviews <= 0 && comments.isEmpty) {
          return _buildNoReviewsState();
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildRatingSummaryCard(
              averageRating: avgRating,
              totalReviews: totalReviews,
              breakdown: breakdown,
            ),
            if (comments.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                _tr('delivery_men_section.comments', 'Comments'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: black,
                ),
              ),
              const SizedBox(height: 10),
              ...comments.map(_buildCommentCard),
            ],
          ],
        );
      },
    );
  }

  Widget _buildCommentSkeletonCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: lightGrey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 22,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const Spacer(),
              Container(
                width: 86,
                height: 12,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            height: 12,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: 180,
            height: 12,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentsErrorState(int driverId, WidgetRef sheetRef) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.wifi_off_rounded, size: 34, color: greyText),
            const SizedBox(height: 10),
            Text(
              _tr(
                'delivery_men_section.failed_load_reviews',
                'Could not load reviews',
              ),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: greyText,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () =>
                  sheetRef.invalidate(driverCommentsProvider(driverId)),
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: Text(_tr('common.retry', 'Retry')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoReviewsState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: primaryYellow.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.reviews, size: 40, color: primaryYellow),
          ),
          const SizedBox(height: 16),
          Text(
            _tr('delivery_men_section.no_reviews_yet', 'لا توجد تقييمات بعد'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: greyText,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _tr(
              'delivery_men_section.be_the_first_to_review',
              'كن أول من يقيم',
            ),
            style: TextStyle(fontSize: 14, color: greyText.withOpacity(0.7)),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingSummaryCard({
    required double averageRating,
    required int totalReviews,
    required List<Map<String, dynamic>> breakdown,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: lightGrey),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                averageRating.toStringAsFixed(1),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: black,
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.star_rounded, color: primaryYellow, size: 20),
              const Spacer(),
              Text(
                _tr(
                  'delivery_men_section.reviews_total',
                  '{count} reviews',
                ).replaceAll('{count}', totalReviews.toString()),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: greyText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...breakdown.map(_buildBreakdownRow),
        ],
      ),
    );
  }

  Widget _buildBreakdownRow(Map<String, dynamic> row) {
    final stars = _parseInt(row['stars']) ?? 0;
    final count = _parseInt(row['count']) ?? 0;
    final percentage = _parseDouble(row['percentage']) ?? 0.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(
            width: 24,
            child: Text(
              '$stars',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: black,
              ),
            ),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.star_rounded, size: 14, color: primaryYellow),
          const SizedBox(width: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                minHeight: 7,
                value: (percentage / 100).clamp(0.0, 1.0),
                backgroundColor: lightGrey,
                valueColor: const AlwaysStoppedAnimation<Color>(primaryYellow),
              ),
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 46,
            child: Text(
              '${percentage.toStringAsFixed(1)}%',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11,
                color: greyText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 24,
            child: Text(
              '$count',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11,
                color: greyText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentCard(Map<String, dynamic> comment) {
    final rating = _parseInt(comment['rating']) ?? 0;
    final commentText = TextSanitizer.stripUnsupportedEmoji(
      (comment['comment'] ?? '').toString(),
    );
    final reviewerName = TextSanitizer.stripUnsupportedEmoji(
      (comment['reviewer_name'] ?? _tr('common.anonymous', 'Anonymous'))
          .toString(),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: lightGrey),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: primaryYellow.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(1),
                        decoration: BoxDecoration(
                          color: primaryYellow,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Icon(Icons.star, size: 10, color: white),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '$rating',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: black,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(
                  reviewerName,
                  style: TextStyle(
                    color: greyText,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (commentText.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                commentText,
                style: const TextStyle(fontSize: 14, color: black, height: 1.5),
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _normalizeRatingBreakdown(dynamic breakdownRaw) {
    final mapByStars = <int, Map<String, dynamic>>{};

    if (breakdownRaw is List) {
      for (final item in breakdownRaw) {
        if (item is Map<String, dynamic>) {
          final stars = _parseInt(item['stars']);
          if (stars != null && stars >= 1 && stars <= 5) {
            mapByStars[stars] = item;
          }
        }
      }
    }

    final normalized = <Map<String, dynamic>>[];
    for (int stars = 5; stars >= 1; stars--) {
      final existing = mapByStars[stars];
      normalized.add(
        existing ?? {'stars': stars, 'count': 0, 'percentage': 0.0},
      );
    }
    return normalized;
  }

  int? _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  double? _parseDouble(dynamic value) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  Widget _buildStatsTab(DeliveryDriver driver) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStatItem(
            _tr(
              'delivery_men_section.deliveries_this_month',
              'إجمالي التوصيلات هذا الأسبوع',
            ),
            '${driver.totalDeliveries ?? 0}',
            Icons.local_shipping,
          ),
          _buildStatItem(
            _tr('delivery_men_section.customer_reviews', 'تقييمات العملاء'),
            '${driver.reviewsCount ?? 0}',
            Icons.reviews,
          ),
          _buildStatItem(
            _tr('delivery_men_section.average_rating', 'متوسط التقييم'),
            (driver.rating ?? 0.0).toStringAsFixed(1),
            Icons.star,
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  secondaryRed.withOpacity(0.05),
                  primaryYellow.withOpacity(0.05),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: secondaryRed.withOpacity(0.1)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _tr(
                      'delivery_men_section.delivery_time_estimate',
                      'الوقت المتوقع للتوصيل',
                    ),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: greyText,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _estimateDeliveryTime(
                      driver.totalDeliveries ?? 0,
                      driver.rating ?? 0.0,
                    ),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: secondaryRed,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _tr(
                      'delivery_men_section.delivery_time_estimate_description',
                      'بناءً على الأداء السابق',
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      color: greyText.withOpacity(0.6),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatItem(String title, String value, IconData icon) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: lightGrey),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: primaryYellow.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: primaryYellow),
        ),
        title: Text(
          title,
          style: TextStyle(color: greyText, fontWeight: FontWeight.w600),
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: secondaryRed.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: secondaryRed,
            ),
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _convertDriversToCardFormat(
    List<DeliveryDriver> drivers,
  ) {
    return drivers.map((driver) {
      return {
        'id': driver.id?.toString() ?? '0',
        'name':
            driver.name ??
            _tr('delivery_man_card.unknown_driver', 'سائق غير معروف'),
        'image': driver.avatar,
        'rating': driver.rating ?? 0.0,
        'reviews': driver.reviewsCount ?? 0,
        'deliveryTime': _estimateDeliveryTime(
          driver.totalDeliveries ?? 0,
          driver.rating ?? 0.0,
        ),
        'category': _tr('common.all_categories', 'جميع الفئات'),
        'type': 'delivery_man',
        'deliveries': driver.totalDeliveries ?? 0,
        'driver': driver,
      };
    }).toList();
  }

  String _estimateDeliveryTime(int totalDeliveries, double rating) {
    if (totalDeliveries > 1000 && rating >= 4.5) {
      return _tr('common.15_25_min', '15-25 دقيقة');
    } else if (totalDeliveries > 500 && rating >= 4.0) {
      return _tr('common.15_25_min', '15-25 دقيقة');
    } else {
      return _tr('common.15_25_min', '15-25 دقيقة');
    }
  }

  List<Map<String, dynamic>> _getSortedDeliveryMen(
    List<DeliveryDriver> drivers,
  ) {
    List<Map<String, dynamic>> deliveryMen = _convertDriversToCardFormat(
      drivers,
    );
    deliveryMen.sort(
      (a, b) => (b['rating'] as double).compareTo(a['rating'] as double),
    );
    return deliveryMen;
  }
  // Replace the build method and _buildErrorState in DeliveryMenSection:

  @override
  Widget build(BuildContext context) {
    final deliveryDriversAsync = ref.watch(deliveryDriversProvider);

    return deliveryDriversAsync.when(
      loading: () => _buildLoadingState(),
      // ✅ Show skeleton on error instead of error message
      error: (error, stack) =>
          _buildLoadingState(), // Changed from _buildErrorState
      data: (drivers) {
        final allDeliveryMen = _getSortedDeliveryMen(drivers);

        if (allDeliveryMen.isEmpty) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _tr(
                      'delivery_men_section.our_delivery_team',
                      'فريق التوصيل لدينا',
                    ),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: black,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: secondaryRed.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${drivers.length} ${_tr('common.drivers', 'سائق')}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: secondaryRed,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                children: allDeliveryMen
                    .map(
                      (deliveryMan) => DeliveryManCard(
                        deliveryMan: deliveryMan,
                        onTap: () => _onDriverTap(
                          deliveryMan['driver'] as DeliveryDriver,
                          context,
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 20),
          ],
        );
      },
    );
  }

  // ✅ You can now remove _buildErrorState method completely
  // It's no longer needed since we show skeleton on error
  Widget _buildLoadingState() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 150,
                height: 24,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              Container(
                width: 80,
                height: 24,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(
            children: [
              _buildSkeletonCard(),
              _buildSkeletonCard(),
              _buildSkeletonCard(),
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildSkeletonCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(color: lightGrey, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 120,
                  height: 16,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 80,
                  height: 14,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 100,
                  height: 14,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 70,
            height: 30,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ],
      ),
    );
  }
}
