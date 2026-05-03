import 'package:flutter/foundation.dart';

@immutable
class DeliveryDriver {
  final int? id;
  final String? name;
  final String? avatar;
  final int? reviewsCount;
  final double? rating;
  final int? totalDeliveries;
  final dynamic status;
  final Map<String, dynamic>? reviewsSummary;
  final List<dynamic>? comments;

  DeliveryDriver({
    this.id,
    this.name,
    this.avatar,
    this.reviewsCount,
    this.rating,
    this.totalDeliveries,
    this.status,
    this.reviewsSummary,
    this.comments,
  });

  factory DeliveryDriver.fromJson(Map<String, dynamic> json) {
    // Handle the typo in API response - 'avater' instead of 'avatar'
    final avatar = json['avater'] ?? json['avatar'];

    // Handle rating as string from API
    double? rating;
    if (json['avg_rating'] != null) {
      if (json['avg_rating'] is String) {
        rating = double.tryParse(json['avg_rating']);
      } else if (json['avg_rating'] is num) {
        rating = (json['avg_rating'] as num).toDouble();
      }
    }

    return DeliveryDriver(
      id: _parseInt(json['id']),
      name: json['name'] as String?,
      avatar: avatar as String?,
      reviewsCount: _parseInt(json['reviews_count']),
      rating: rating,
      totalDeliveries: _parseInt(json['total_deliveries']),
      status: json['status'],
      reviewsSummary: json['reviews_summary'] is Map<String, dynamic>
          ? json['reviews_summary'] as Map<String, dynamic>
          : null,
      comments: json['comments'] as List<dynamic>?,
    );
  }

  static int? _parseInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  // Empty constructor for error handling
  factory DeliveryDriver.empty() {
    return DeliveryDriver(
      id: 0,
      name: 'Unknown Driver',
      avatar: null,
      reviewsCount: 0,
      rating: 0.0,
      totalDeliveries: 0,
      status: false,
      reviewsSummary: const {
        'average_rating': 0.0,
        'total_reviews': 0,
        'rating_breakdown': <dynamic>[],
      },
      comments: [],
    );
  }

  bool get isEmpty => id == 0;
  bool get isActive {
    if (status is bool) return status as bool;
    if (status is num) return (status as num) != 0;
    if (status is String) {
      final normalized = (status as String).toLowerCase().trim();
      return normalized == '1' ||
          normalized == 'true' ||
          normalized == 'approved' ||
          normalized == 'active';
    }
    return false;
  }

  // Get comments as List<Map<String, dynamic>> for easier access
  List<Map<String, dynamic>> get formattedComments {
    if (comments == null) return [];
    return comments!.map((comment) {
      if (comment is Map<String, dynamic>) {
        return comment;
      }
      return <String, dynamic>{};
    }).toList();
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'avatar': avatar,
      'reviews_count': reviewsCount,
      'avg_rating': rating,
      'total_deliveries': totalDeliveries,
      'status': status,
      'reviews_summary': reviewsSummary,
      'comments': comments,
    };
  }

  @override
  String toString() {
    return 'DeliveryDriver{id: $id, name: $name, rating: $rating, deliveries: $totalDeliveries, status: $status, reviews: $reviewsCount}';
  }
}
