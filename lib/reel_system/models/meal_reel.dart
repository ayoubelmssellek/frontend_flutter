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
