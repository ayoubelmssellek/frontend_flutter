// models/delivery_driver_stats_model.dart

import 'package:food_app/utils/text_sanitizer.dart';

/// Matches GET /api/admin/delivery-driver-stats/{driverId} response.
class DeliveryDriverStats {
  final int driverId;
  final String driverName;
  final String? avatar;
  final PeriodStats totals;
  final PeriodStats today;
  final PeriodStats thisWeek;
  final PeriodStats thisMonth;
  final PeriodStats thisYear;

  DeliveryDriverStats({
    required this.driverId,
    required this.driverName,
    this.avatar,
    required this.totals,
    required this.today,
    required this.thisWeek,
    required this.thisMonth,
    required this.thisYear,
  });

  factory DeliveryDriverStats.fromJson(Map<String, dynamic> json) {
    return DeliveryDriverStats(
      driverId: json['driver_id'] as int? ?? 0,
      driverName: json['driver_name'] as String? ?? '',
      avatar: json['avatar'] as String?,
      totals: PeriodStats.fromJson(
        json['totals'] as Map<String, dynamic>? ?? {},
      ),
      today: PeriodStats.fromJson(json['today'] as Map<String, dynamic>? ?? {}),
      thisWeek: PeriodStats.fromJson(
        json['this_week'] as Map<String, dynamic>? ?? {},
      ),
      thisMonth: PeriodStats.fromJson(
        json['this_month'] as Map<String, dynamic>? ?? {},
      ),
      thisYear: PeriodStats.fromJson(
        json['this_year'] as Map<String, dynamic>? ?? {},
      ),
    );
  }
}

class CancellationReason {
  final String reason;
  final int count;

  CancellationReason({required this.reason, required this.count});

  factory CancellationReason.fromJson(Map<String, dynamic> json) {
    return CancellationReason(
      reason: json['reason'] as String? ?? 'No reason provided',
      count: json['count'] as int? ?? 0,
    );
  }
}

class CancelledByDriver {
  final int count;
  final List<CancellationReason> reasons;

  CancelledByDriver({required this.count, required this.reasons});

  factory CancelledByDriver.fromJson(Map<String, dynamic>? json) {
    if (json == null) return CancelledByDriver(count: 0, reasons: []);
    return CancelledByDriver(
      count: json['count'] as int? ?? 0,
      reasons:
          (json['reasons'] as List<dynamic>?)
              ?.map(
                (r) => CancellationReason.fromJson(r as Map<String, dynamic>),
              )
              .toList() ??
          [],
    );
  }
}

class PeriodStats {
  final int acceptedOrders;
  final int deliveredOrders;
  final int cancelledOrders;
  final double earnings;
  final CancelledByDriver cancelledByDriver;

  PeriodStats({
    required this.acceptedOrders,
    required this.deliveredOrders,
    required this.cancelledOrders,
    required this.earnings,
    required this.cancelledByDriver,
  });

  factory PeriodStats.fromJson(Map<String, dynamic> json) {
    return PeriodStats(
      acceptedOrders: json['accepted_orders'] as int? ?? 0,
      deliveredOrders: json['delivered_orders'] as int? ?? 0,
      cancelledOrders: json['cancelled_orders'] as int? ?? 0,
      earnings: (json['earnings'] is int)
          ? (json['earnings'] as int).toDouble()
          : (json['earnings'] as num?)?.toDouble() ?? 0.0,
      cancelledByDriver: CancelledByDriver.fromJson(
        json['cancelled_by_driver'] as Map<String, dynamic>?,
      ),
    );
  }
}

/// Used by GET /api/admin/delivery-driver-reviews/{driverId}
/// and GET /api/admin/delivery-driver-comments/{driverId}
class DriverReview {
  final double rating;
  final String? comment;
  final String reviewerName;
  final DateTime createdAt;

  DriverReview({
    required this.rating,
    this.comment,
    required this.reviewerName,
    required this.createdAt,
  });

  factory DriverReview.fromJson(Map<String, dynamic> json) {
    return DriverReview(
      rating: (json['rating'] is int)
          ? (json['rating'] as int).toDouble()
          : (json['rating'] as num?)?.toDouble() ?? 0.0,
      comment: json['comment'] == null
          ? null
          : TextSanitizer.stripUnsupportedEmoji(json['comment'].toString()),
      reviewerName: TextSanitizer.stripUnsupportedEmoji(
        json['reviewer_name']?.toString() ?? 'Anonymous',
      ),
      createdAt:
          DateTime.tryParse(json['created_at'] as String? ?? '') ??
          DateTime(1970),
    );
  }
}
