import 'package:food_app/models/shop_model.dart';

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
  final DateTime? createdAt;
  final List<ReelLinkedItem> items;
  final String? openingTime;
  final String? closingTime;
  final int? isAvailable;
  final int? isActive;
  final String shopCover;
  final String shopLocation;
  final String shopPhone;
  final String businessType;

  /// Same open rule as the store page: hours, plus an explicit off switch.
  /// A missing availability flag stays open.
  bool get isStoreOpen => Shop.fromCartItem({
        'business_owner_id': restaurantId,
        'restaurantName': restaurantName,
        'opening_time': openingTime,
        'closing_time': closingTime,
        'is_available': isAvailable,
        'is_active': isActive,
        'business_type': businessType,
      }).isOpen;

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
    this.createdAt,
    this.items = const [],
    this.openingTime,
    this.closingTime,
    this.isAvailable,
    this.isActive,
    this.shopCover = '',
    this.shopLocation = '',
    this.shopPhone = '',
    this.businessType = 'store',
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
      createdAt: DateTime.tryParse((json['created_at'] as String?) ?? ''),
      items: ReelLinkedItem.listFrom(json['items'], json),
      openingTime: _clock(json['opening_time']),
      closingTime: _clock(json['closing_time']),
      isAvailable: _flag(json['is_available']),
      isActive: _flag(json['is_active']),
      shopCover: (json['shop_cover'] as String?) ?? '',
      shopLocation: (json['shop_location'] as String?) ?? '',
      shopPhone: (json['shop_phone'] as String?) ?? '',
      businessType: (json['business_type'] as String?) ?? 'store',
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
      createdAt: createdAt,
      items: items,
      openingTime: openingTime,
      closingTime: closingTime,
      isAvailable: isAvailable,
      isActive: isActive,
      shopCover: shopCover,
      shopLocation: shopLocation,
      shopPhone: shopPhone,
      businessType: businessType,
    );
  }
}

String? _clock(dynamic raw) {
  final text = raw?.toString().trim() ?? '';
  if (!text.contains(':')) return null;
  return text;
}

int? _flag(dynamic raw) {
  if (raw == null) return null;
  if (raw is bool) return raw ? 1 : 0;
  if (raw is num) return raw.toInt();
  final text = raw.toString().trim().toLowerCase();
  if (text == '1' || text == 'true') return 1;
  if (text == '0' || text == 'false') return 0;
  return int.tryParse(text);
}

class ReelLinkedItem {
  final String kind;
  final int id;
  final String name;
  final String image;
  final double? price;
  final double? basePrice;
  final double? finalPrice;
  final bool hasOffer;
  final double discountAmount;
  final bool isVariablePrice;
  final String? unit;

  const ReelLinkedItem({
    required this.kind,
    required this.id,
    required this.name,
    this.image = '',
    this.price,
    this.basePrice,
    this.finalPrice,
    this.hasOffer = false,
    this.discountAmount = 0,
    this.isVariablePrice = false,
    this.unit,
  });

  bool get isPack => kind == 'pack';

  bool get canAddToCart => id > 0 && !isVariablePrice;

  static List<ReelLinkedItem> listFrom(dynamic raw, Map<String, dynamic> reelJson) {
    final parsed = <ReelLinkedItem>[];
    if (raw is List) {
      for (final row in raw) {
        if (row is Map) {
          final item = ReelLinkedItem.fromJson(Map<String, dynamic>.from(row));
          if (item.id > 0 && item.name.isNotEmpty) parsed.add(item);
        }
      }
    }
    if (parsed.isNotEmpty) return parsed;

    final mealId = (reelJson['meal_id'] as num?)?.toInt() ?? 0;
    if (mealId <= 0) return parsed;
    return [
      ReelLinkedItem(
        kind: 'product',
        id: mealId,
        name: (reelJson['meal_name'] as String?) ?? '',
        image: (reelJson['product_image'] as String?) ?? '',
        price: (reelJson['meal_price'] as num?)?.toDouble() ?? 0,
        finalPrice: (reelJson['meal_price'] as num?)?.toDouble() ?? 0,
      ),
    ];
  }

  factory ReelLinkedItem.fromJson(Map<String, dynamic> json) {
    final variable = json['is_variable_price'] == true ||
        json['is_variable_price'] == 1 ||
        json['is_variable_price'] == '1';
    final priceRaw = json['final_price'] ?? json['price'];
    return ReelLinkedItem(
      kind: (json['kind'] as String?) ?? 'product',
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: (json['name'] as String?) ?? '',
      image: (json['image'] as String?) ?? '',
      price: variable || priceRaw == null ? null : (priceRaw as num).toDouble(),
      basePrice: (json['base_price'] as num?)?.toDouble(),
      finalPrice: variable ? null : (json['final_price'] as num?)?.toDouble(),
      hasOffer: json['has_offer'] == true,
      discountAmount: (json['discount_amount'] as num?)?.toDouble() ?? 0,
      isVariablePrice: variable,
      unit: json['unit'] as String?,
    );
  }
}
