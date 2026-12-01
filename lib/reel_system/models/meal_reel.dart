class MealReel {
  final int id;
  final String videoUrl;
  final String? hlsUrl;
  final String thumbnailUrl;
  final String? previewGifUrl;
  final int duration;
  final int restaurantId;
  final String restaurantName;
  final String restaurantLogo;
  final int mealId;
  final String mealName;
  final String productImage;
  final double mealPrice;
  final String mealDescription;
  final String mealCategory;
  final double mealRating;
  final int reviewCount;
  final String distanceLabel;
  final int views;
  final int likes;
  final int comments;
  final int shares;
  final bool isLiked;

  const MealReel({
    required this.id,
    required this.videoUrl,
    this.hlsUrl,
    required this.thumbnailUrl,
    this.previewGifUrl,
    required this.duration,
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantLogo,
    required this.mealId,
    required this.mealName,
    this.productImage = '',
    required this.mealPrice,
    required this.mealDescription,
    required this.mealCategory,
    required this.mealRating,
    required this.reviewCount,
    required this.distanceLabel,
    required this.views,
    required this.likes,
    required this.comments,
    required this.shares,
    required this.isLiked,
  });

  factory MealReel.fromJson(Map<String, dynamic> json) {
    return MealReel(
      id: (json['id'] as num?)?.toInt() ?? 0,
      videoUrl: (json['video_url'] as String?) ?? '',
      hlsUrl: json['hls_url'] as String?,
      thumbnailUrl: (json['thumbnail_url'] as String?) ?? '',
      previewGifUrl: json['preview_gif_url'] as String?,
      duration: (json['duration'] as num?)?.toInt() ?? 0,
      restaurantId: (json['restaurant_id'] as num?)?.toInt() ?? 0,
      restaurantName: (json['restaurant_name'] as String?) ?? '',
      restaurantLogo: (json['restaurant_logo'] as String?) ?? '',
      mealId: (json['meal_id'] as num?)?.toInt() ?? 0,
      mealName: (json['meal_name'] as String?) ?? '',
      productImage: (json['product_image'] as String?) ?? '',
      mealPrice: (json['meal_price'] as num?)?.toDouble() ?? 0,
      mealDescription: (json['meal_description'] as String?) ?? '',
      mealCategory: (json['meal_category'] as String?) ?? 'Reels',
      mealRating: (json['meal_rating'] as num?)?.toDouble() ?? 0,
      reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
      distanceLabel: (json['distance_label'] as String?) ?? '',
      views: (json['views'] as num?)?.toInt() ?? 0,
      likes: (json['likes'] as num?)?.toInt() ?? 0,
      comments: (json['comments'] as num?)?.toInt() ?? 0,
      shares: (json['shares'] as num?)?.toInt() ?? 0,
      isLiked: json['is_liked'] == true,
    );
  }

  MealReel copyWith({
    int? views,
    int? likes,
    int? comments,
    int? shares,
    bool? isLiked,
  }) {
    return MealReel(
      id: id,
      videoUrl: videoUrl,
      hlsUrl: hlsUrl,
      thumbnailUrl: thumbnailUrl,
      previewGifUrl: previewGifUrl,
      duration: duration,
      restaurantId: restaurantId,
      restaurantName: restaurantName,
      restaurantLogo: restaurantLogo,
      mealId: mealId,
      mealName: mealName,
      productImage: productImage,
      mealPrice: mealPrice,
      mealDescription: mealDescription,
      mealCategory: mealCategory,
      mealRating: mealRating,
      reviewCount: reviewCount,
      distanceLabel: distanceLabel,
      views: views ?? this.views,
      likes: likes ?? this.likes,
      comments: comments ?? this.comments,
      shares: shares ?? this.shares,
      isLiked: isLiked ?? this.isLiked,
    );
  }
}
