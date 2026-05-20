// pages/delivery_admin_pages/widgets/driver_details_page.dart
// ignore_for_file: use_build_context_synchronously
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/models/delivery_driver_stats_model.dart';
import 'package:food_app/models/delivery_man_model.dart';
import 'package:food_app/providers/delivery_admin_providers/admin_providers.dart';

import 'update_rating_bottom_sheet.dart';

class DriverDetailsPage extends ConsumerStatefulWidget {
  final DeliveryMan deliveryMan;

  const DriverDetailsPage({super.key, required this.deliveryMan});

  @override
  ConsumerState<DriverDetailsPage> createState() => _DriverDetailsPageState();
}

class _DriverDetailsPageState extends ConsumerState<DriverDetailsPage> {
  late DeliveryMan _deliveryMan;

  String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
        return 'approved_delivery_men_page.status_approved'.tr();
      case 'pending':
        return 'approved_delivery_men_page.status_pending'.tr();
      case 'rejected':
        return 'approved_delivery_men_page.status_rejected'.tr();
      case 'unverified':
        return 'approved_delivery_men_page.status_unverified'.tr();
      case 'banned':
        return 'approved_delivery_men_page.status_banned'.tr();
      default:
        return status;
    }
  }

  @override
  void initState() {
    super.initState();
    _deliveryMan = widget.deliveryMan;
  }

  void _showUpdateRatingDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => UpdateRatingBottomSheet(
        driverId: _deliveryMan.id,
        currentRating: _deliveryMan.avgRating,
        onRatingUpdated: (newRating) {
          ref.invalidate(approvedDeliveryMenProvider);
          ref.invalidate(deliveryDriverStatsByIdProvider(_deliveryMan.id));
        },
      ),
    );
  }

  void _showUpdateStatusDialog() {
    final statuses = [
      {
        'value': 'approved',
        'label': 'approved_delivery_men_page.status_approved'.tr(),
        'color': Colors.green,
      },
      {
        'value': 'pending',
        'label': 'approved_delivery_men_page.status_pending'.tr(),
        'color': Colors.orange,
      },
      {
        'value': 'rejected',
        'label': 'approved_delivery_men_page.status_rejected'.tr(),
        'color': Colors.red,
      },
      {
        'value': 'unverified',
        'label': 'approved_delivery_men_page.status_unverified'.tr(),
        'color': Colors.grey,
      },
      {
        'value': 'banned',
        'label': 'approved_delivery_men_page.status_banned'.tr(),
        'color': Colors.black,
      },
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.edit, color: Colors.blue, size: 24),
                  const SizedBox(width: 12),
                  Text(
                    'approved_delivery_men_page.update_driver_status'.tr(),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade800,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.grey),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Text(
                'approved_delivery_men_page.select_new_status_for'.tr(
                  namedArgs: {'name': _deliveryMan.name},
                ),
                style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 10),
              ...statuses.map((status) {
                return ListTile(
                  leading: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: status['color'] as Color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  title: Text(
                    status['label'] as String,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey.shade800,
                    ),
                  ),
                  trailing: _deliveryMan.status == status['value']
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : null,
                  onTap: () async {
                    Navigator.pop(context);
                    await _updateDriverStatus(
                      _deliveryMan.id,
                      status['value'] as String,
                    );
                  },
                );
              }).toList(),
              const SizedBox(height: 10),
            ],
          ),
        );
      },
    );
  }

  Future<void> _updateDriverStatus(int driverId, String newStatus) async {
    try {
      final result = await ref.refresh(
        updateDriverStatusProvider((
          driverId: driverId,
          status: newStatus,
        )).future,
      );

      if (result['success'] == true) {
        // ✅ Extract message_key from backend
        final messageKey = ErrorMapper.extractMessageKey(result);
        if (messageKey != null) {
          MessageHandler.showMessage(ref.context, messageKey);
        } else {
          MessageHandler.showMessage(
            ref.context,
            'admin.success.status_updated',
          );
        }

        ref.invalidate(approvedDeliveryMenProvider);
        setState(() {
          _deliveryMan = _deliveryMan.copyWith(status: newStatus);
        });
      } else {
        // ✅ Extract error_key from backend
        final errorKey = ErrorMapper.extractMessageKey(result);
        if (errorKey != null) {
          MessageHandler.showMessage(ref.context, errorKey);
        } else {
          MessageHandler.showMessage(
            ref.context,
            'admin.errors.status_update_failed',
          );
        }
      }
    } catch (e) {
      // This shouldn't happen now because repository returns Map, not throws
      MessageHandler.showMessage(ref.context, 'error.unknown');
    }
  }

  Widget _buildStatusBadge(String status) {
    Color color;
    String label;

    switch (status) {
      case 'approved':
        color = Colors.green;
        label = 'approved_delivery_men_page.status_approved'.tr();
        break;
      case 'pending':
        color = Colors.orange;
        label = 'approved_delivery_men_page.status_pending'.tr();
        break;
      case 'rejected':
        color = Colors.red;
        label = 'approved_delivery_men_page.status_rejected'.tr();
        break;
      case 'unverified':
        color = Colors.grey;
        label = 'approved_delivery_men_page.status_unverified'.tr();
        break;
      case 'banned':
        color = Colors.black;
        label = 'approved_delivery_men_page.status_banned'.tr();
        break;
      default:
        color = Colors.grey;
        label = status.toUpperCase();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final driverStatsAsync = ref.watch(
      deliveryDriverStatsByIdProvider(_deliveryMan.id),
    );

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Text(
          _deliveryMan.name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit, color: Colors.white),
            onPressed: _showUpdateStatusDialog,
            tooltip: 'driver_details_page.update_status'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.star, color: Colors.amber),
            onPressed: _showUpdateRatingDialog,
            tooltip: 'driver_details_page.update_rating'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: () {
              ref.invalidate(deliveryDriverStatsByIdProvider(_deliveryMan.id));
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Profile Header Card
            _buildProfileHeader(),
            const SizedBox(height: 24),
            // Statistics Section
            _buildStatisticsSection(driverStatsAsync),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeader() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.green.shade50, Colors.blue.shade50],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            blurRadius: 15,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          // Avatar
          GestureDetector(
            onTap: () {
              final fullUrl = ImageHelper.getImageUrl(_deliveryMan.avatar);
              if (ImageHelper.isValidUrl(fullUrl)) {
                showDialog(
                  context: context,
                  builder: (context) => Dialog(
                    backgroundColor: Colors.black87,
                    child: CustomNetworkImage(
                      imageUrl: _deliveryMan.avatar,
                      width: 300,
                      height: 300,
                      fit: BoxFit.contain,
                      placeholder: 'avatar',
                    ),
                  ),
                );
              }
            },
            child: Stack(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.green, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.green.withOpacity(0.3),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: CustomNetworkImage(
                      imageUrl: _deliveryMan.avatar,
                      width: 80,
                      height: 80,
                      fit: BoxFit.cover,
                      placeholder: 'avatar',
                    ),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: _deliveryMan.isActive ? Colors.green : Colors.grey,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _deliveryMan.name,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Colors.blueGrey,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _deliveryMan.phone,
                  style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.star, color: Colors.amber, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            (_deliveryMan.avgRating ?? 0.0).toStringAsFixed(1),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.amber,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _buildStatusBadge(_deliveryMan.status),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _deliveryMan.isActive
                            ? Colors.green.shade50
                            : Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _deliveryMan.isActive
                              ? Colors.green
                              : Colors.grey,
                        ),
                      ),
                      child: Text(
                        _deliveryMan.isActive
                            ? 'driver_details_page.online'.tr()
                            : 'driver_details_page.offline'.tr(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: _deliveryMan.isActive
                              ? Colors.green
                              : Colors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatisticsSection(AsyncValue<DeliveryDriverStats?> driverStatsAsync) {
    final reviewsAsync = ref.watch(driverReviewsByIdProvider(_deliveryMan.id));
    return driverStatsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, _) => _buildErrorCard(
        'driver_details_page.failed_load_statistics',
        () => ref.invalidate(deliveryDriverStatsByIdProvider(_deliveryMan.id)),
      ),
      data: (driverStats) {
        if (driverStats == null) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Center(child: Text('driver_details_page.no_statistics'.tr(), style: const TextStyle(color: Colors.grey))),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('driver_details_page.performance_statistics'.tr(),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
            const SizedBox(height: 16),
            _buildPeriodCard('driver_details_page.totals'.tr(), const Color(0xFF5C6BC0), driverStats.totals),
            const SizedBox(height: 16),
            _buildPeriodCard('driver_details_page.today'.tr(), Colors.blue, driverStats.today),
            const SizedBox(height: 16),
            _buildPeriodCard('driver_details_page.this_week'.tr(), Colors.green, driverStats.thisWeek),
            const SizedBox(height: 16),
            _buildPeriodCard('driver_details_page.this_month'.tr(), Colors.orange, driverStats.thisMonth),
            const SizedBox(height: 16),
            _buildPeriodCard('driver_details_page.this_year'.tr(), Colors.purple, driverStats.thisYear),
            const SizedBox(height: 24),
            _buildReviewsFromProvider(reviewsAsync),
          ],
        );
      },
    );
  }

  Widget _buildErrorCard(String labelKey, VoidCallback onRetry) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          const Icon(Icons.error_outline, color: Colors.red, size: 48),
          const SizedBox(height: 16),
          Text(labelKey.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.red)),
          const SizedBox(height: 8),
          ElevatedButton(onPressed: onRetry, child: Text('common.try_again'.tr())),
        ],
      ),
    );
  }

  Widget _buildPeriodCard(String periodName, Color color, PeriodStats stats) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(width: 4, height: 20, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 12),
            Text(periodName, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
          ]),
          const SizedBox(height: 16),
          _buildStatRow('driver_details_page.accepted_orders'.tr(), stats.acceptedOrders.toString(), Icons.check_circle, Colors.green),
          const SizedBox(height: 10),
          _buildStatRow('driver_details_page.delivered_orders'.tr(), stats.deliveredOrders.toString(), Icons.local_shipping, Colors.blue),
          const SizedBox(height: 10),
          _buildStatRow('driver_details_page.cancelled_orders'.tr(), stats.cancelledOrders.toString(), Icons.cancel_outlined, Colors.red),
          const SizedBox(height: 10),
          _buildStatRow(
            'driver_details_page.earnings'.tr(),
            'driver_details_page.earnings_amount'.tr(namedArgs: {'amount': stats.earnings.toStringAsFixed(2)}),
            Icons.attach_money,
            Colors.teal,
          ),
          if (stats.cancelledByDriver.count > 0) ...[
            const SizedBox(height: 10),
            _buildCancelledByDriverSection(stats.cancelledByDriver, color),
          ],
        ],
      ),
    );
  }

  Widget _buildCancelledByDriverSection(CancelledByDriver cbd, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withOpacity(0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 16),
            const SizedBox(width: 6),
            Text(
              'driver_details_page.cancelled_by_driver'.tr(namedArgs: {'count': cbd.count.toString()}),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.red),
            ),
          ]),
          if (cbd.reasons.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...cbd.reasons.map((r) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                'driver_details_page.cancellation_reason_entry'.tr(
                  namedArgs: {'reason': r.reason, 'count': r.count.toString()},
                ),
                style: const TextStyle(fontSize: 12, color: Colors.redAccent),
              ),
            )),
          ],
        ],
      ),
    );
  }

  Widget _buildReviewsFromProvider(AsyncValue<List<DriverReview>> reviewsAsync) {
    return reviewsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (reviews) {
        if (reviews.isEmpty) return const SizedBox.shrink();
        return _buildReviewsSection(reviews);
      },
    );
  }

  Widget _buildStatRow(String label, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withOpacity(0.1), shape: BoxShape.circle),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Colors.blueGrey)),
          ),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _buildReviewsSection(List<DriverReview> reviews) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.1), blurRadius: 10, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('driver_details_page.recent_reviews'.tr(),
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
          const SizedBox(height: 16),
          ...reviews.take(10).map(_buildReviewItem),
        ],
      ),
    );
  }

  Widget _buildReviewItem(DriverReview review) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.person_outline, size: 14, color: Colors.blueGrey),
              const SizedBox(width: 4),
              Text(review.reviewerName,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.blueGrey)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.amber.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.star, color: Colors.amber, size: 13),
                    const SizedBox(width: 3),
                    Text(review.rating.toStringAsFixed(1),
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.amber)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('${review.createdAt.day}/${review.createdAt.month}/${review.createdAt.year}',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            ],
          ),
          if (review.comment != null && review.comment!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(review.comment!, style: const TextStyle(fontSize: 14, color: Colors.blueGrey)),
          ],
        ],
      ),
    );
  }
}
