// models/shop_model.dart
class Shop {
  final int id;
  final String name;
  final String? coverImage;
  final String? avatarImage;
  final double rating;
  final String businessType;
  final bool isOpen;
  final String? description;
  final String? location;
  final List<String> categories;
  final String? openingTime;
  final String? closingTime;
  final String? phone;
  final int isActive;
  final int isAvailable; // ✅ NEW: 1 = available, 0 = temporarily closed by owner
  final bool hasActiveOffers; // ✅ BACKEND SENDS THIS
  final String? offerBadgeText; // ✅ BACKEND SENDS THIS (e.g., "-20%")
  final bool requiresAgeVerification;

  Shop({
    required this.id,
    required this.name,
    this.coverImage,
    this.avatarImage,
    required this.rating,
    required this.businessType,
    required this.isOpen,
    this.description,
    this.location,
    required this.categories,
    this.openingTime,
    this.closingTime,
    this.phone,
    required this.isActive,
    required this.isAvailable, // ✅ NEW: Required field
    this.hasActiveOffers = false,
    this.offerBadgeText,
    this.requiresAgeVerification = false,
  });

  // Convert from JSON (API response)
  factory Shop.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    // The API sends these as true/false. A strict `== 1` made an open store
    // look closed, while a reel still treated true as open and allowed the add.
    final isAvailable = _storedFlag(json['is_available']);
    final isActive = _storedFlag(json['is_active']);
    final rawHasActiveOffers = json['has_active_offers'];
    final hasActiveOffers = rawHasActiveOffers is bool
      ? rawHasActiveOffers
      : (rawHasActiveOffers?.toString() == '1' ||
          rawHasActiveOffers?.toString().toLowerCase() == 'true');
    final rawOfferBadgeText = json['offer_badge_text']?.toString().trim();
    final offerBadgeText =
      (rawOfferBadgeText == null ||
        rawOfferBadgeText.isEmpty ||
        rawOfferBadgeText.toLowerCase() == 'null')
      ? null
      : rawOfferBadgeText;
    final rawResponsibility = json['requires_responsibility_verification'] ??
        json['requires_age_verification'];
    final requiresAge = rawResponsibility is bool
        ? rawResponsibility
        : (rawResponsibility?.toString() == '1' ||
            rawResponsibility?.toString().toLowerCase() == 'true');
    
    return Shop(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      name: json['business_name']?.toString() ?? 'Unknown Business',
      coverImage: json['cover_image']?.toString(),
      avatarImage: json['avatar']?.toString(),
      rating: double.tryParse(json['rating']?.toString() ?? '0.0') ?? 0.0,
      businessType: json['business_type']?.toString() ?? 'General',
      // ✅ UPDATED: isOpen considers BOTH time-based schedule AND manual availability
      isOpen: isActive == 1 &&
              isAvailable == 1 &&
              _isBusinessOpen(
                json['opening_time']?.toString(),
                json['closing_time']?.toString(),
                now,
              ),
      description: json['description']?.toString(),
      location: json['location']?.toString(),
      categories: (json['categories'] as List<dynamic>? ?? [])
          .whereType<String>()
          .where((category) => category.isNotEmpty)
          .toList(),
      openingTime: json['opening_time']?.toString(),
      closingTime: json['closing_time']?.toString(),
      phone: json['number_phone']?.toString(),
      isActive: isActive,
      isAvailable: isAvailable, // ✅ Store the value
      hasActiveOffers: hasActiveOffers,
      offerBadgeText: offerBadgeText,
      requiresAgeVerification: requiresAge,
    );
  }

  // Convert to JSON for API calls
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'business_name': name,
      'avatar': avatarImage,
      'cover_image': coverImage,
      'rating': rating,
      'business_type': businessType,
      'is_active': isActive,
      'is_available': isAvailable, // ✅ Include in JSON
      'description': description,
      'location': location,
      'categories': categories,
      'opening_time': openingTime,
      'closing_time': closingTime,
      'number_phone': phone,
      'has_active_offers': hasActiveOffers,
      'offer_badge_text': offerBadgeText,
      'requires_age_verification': requiresAgeVerification,
    };
  }

  static bool _isBusinessOpen(String? openingTime, String? closingTime, DateTime now) {
    if (openingTime == null || closingTime == null) return true;

    try {
      final openParts = openingTime.split(':');
      final openHour = int.parse(openParts[0]);
      final openMinute = int.parse(openParts[1]);

      final closeParts = closingTime.split(':');
      final closeHour = int.parse(closeParts[0]);
      final closeMinute = int.parse(closeParts[1]);

      final openToday = DateTime(now.year, now.month, now.day, openHour, openMinute);
      DateTime closeToday = DateTime(now.year, now.month, now.day, closeHour, closeMinute);

      if (closeToday.isBefore(openToday) || closeToday.isAtSameMomentAs(openToday)) {
        // Overnight hours (e.g. 15:00 → 02:00).
        if (!now.isAfter(closeToday)) {
          // Still after midnight and before/at close.
          return true;
        }
        closeToday = closeToday.add(const Duration(days: 1));
      }

      // Inclusive open/close so "opens at 15:00" is open at 15:00:00.
      return !now.isBefore(openToday) && !now.isAfter(closeToday);
    } catch (e) {
      return true;
    }
  }

  // Create from cart item data
  factory Shop.fromCartItem(Map<String, dynamic> cartItem) {
    final openingTime = _storedClock(cartItem['opening_time']);
    final closingTime = _storedClock(cartItem['closing_time']);
    final isAvailable = _storedFlag(cartItem['is_available']);
    final isActive = _storedFlag(cartItem['is_active']);
    return Shop(
      id: int.tryParse(cartItem['business_owner_id']?.toString() ?? '0') ?? 0,
      name: cartItem['restaurantName']?.toString() ?? 'Restaurant',
      avatarImage: cartItem['shop_avatar']?.toString(),
      coverImage: cartItem['shop_cover']?.toString(),
      rating: double.tryParse(cartItem['shop_rating']?.toString() ?? '0.0') ?? 0.0,
      businessType: cartItem['business_type']?.toString() ?? 'store',
      isOpen: isActive == 1 &&
          isAvailable == 1 &&
          _isBusinessOpen(openingTime, closingTime, DateTime.now()),
      description: cartItem['shop_description']?.toString(),
      location: cartItem['shop_location']?.toString(),
      categories: [],
      openingTime: openingTime,
      closingTime: closingTime,
      phone: cartItem['shop_phone']?.toString(),
      isActive: isActive,
      isAvailable: isAvailable,
      hasActiveOffers: cartItem['has_active_offers'] is bool
          ? cartItem['has_active_offers']
          : (cartItem['has_active_offers']?.toString() == '1' ||
                cartItem['has_active_offers']?.toString().toLowerCase() ==
                    'true'),
      offerBadgeText: (() {
        final raw = cartItem['offer_badge_text']?.toString().trim();
        if (raw == null || raw.isEmpty || raw.toLowerCase() == 'null') {
          return null;
        }
        return raw;
      })(),
    );
  }

  // Copy with method for updates
  Shop copyWith({
    int? id,
    String? name,
    String? image,
    String? coverImage,
    double? rating,
    String? businessType,
    bool? isOpen,
    String? description,
    String? location,
    List<String>? categories,
    String? openingTime,
    String? closingTime,
    String? phone,
    int? isActive,
    int? isAvailable, // ✅ NEW: Can update availability
    bool? hasActiveOffers,
    String? offerBadgeText,
  }) {
    return Shop(
      id: id ?? this.id,
      name: name ?? this.name,
      avatarImage: avatarImage ?? this.avatarImage,
      coverImage: coverImage ?? this.coverImage,
      rating: rating ?? this.rating,
      businessType: businessType ?? this.businessType,
      isOpen: isOpen ?? this.isOpen,
      description: description ?? this.description,
      location: location ?? this.location,
      categories: categories ?? this.categories,
      openingTime: openingTime ?? this.openingTime,
      closingTime: closingTime ?? this.closingTime,
      phone: phone ?? this.phone,
      isActive: isActive ?? this.isActive,
      isAvailable: isAvailable ?? this.isAvailable, // ✅ NEW
      hasActiveOffers: hasActiveOffers ?? this.hasActiveOffers,
      offerBadgeText: offerBadgeText ?? this.offerBadgeText,
    );
  }

  @override
  String toString() {
    return 'Shop(id: $id, name: $name, rating: $rating, isOpen: $isOpen, isAvailable: $isAvailable)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Shop && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

String? _storedClock(dynamic raw) {
  final text = raw?.toString().trim() ?? '';
  if (!text.contains(':')) return null;
  return text;
}

int _storedFlag(dynamic raw, {int fallback = 1}) {
  if (raw == null) return fallback;
  if (raw is bool) return raw ? 1 : 0;
  if (raw is num) return raw.toInt();
  final text = raw.toString().trim().toLowerCase();
  if (text == '1' || text == 'true') return 1;
  if (text == '0' || text == 'false') return 0;
  return int.tryParse(text) ?? fallback;
}