import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class FavoriteItem {
  const FavoriteItem({
    required this.type,
    required this.favoritableId,
    this.businessOwnerId,
    this.title,
    this.subtitle,
    this.image,
  });

  final String type; // store | product
  final int favoritableId;
  final int? businessOwnerId;
  final String? title;
  final String? subtitle;
  final String? image;

  bool get isStore => type == 'store';
  bool get isProduct => type == 'product';

  String get key => '$type:$favoritableId';

  factory FavoriteItem.fromJson(Map<String, dynamic> json) {
    return FavoriteItem(
      type: (json['type'] ?? json['favoritable_type'] ?? 'store')
          .toString()
          .toLowerCase(),
      favoritableId: int.tryParse(
            '${json['favoritable_id'] ?? json['id'] ?? 0}',
          ) ??
          0,
      businessOwnerId: int.tryParse(
        '${json['business_owner_id'] ?? ''}',
      ),
      title: json['title']?.toString(),
      subtitle: json['subtitle']?.toString(),
      image: json['image']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type,
        'favoritable_id': favoritableId,
        'business_owner_id': businessOwnerId,
        'title': title,
        'subtitle': subtitle,
        'image': image,
      };
}

class FavoritesLocalStore {
  FavoritesLocalStore._();
  static final FavoritesLocalStore instance = FavoritesLocalStore._();

  static const _key = 'client_favorites.v2';
  static const _legacyKey = 'client_favorites.v1';
  List<FavoriteItem>? _mem;

  List<FavoriteItem>? peek() =>
      _mem == null ? null : List<FavoriteItem>.from(_mem!);

  Future<List<FavoriteItem>> load() async {
    if (_mem != null) return List<FavoriteItem>.from(_mem!);
    final prefs = await SharedPreferences.getInstance();
    // Drop stale v1 cache that could still hold deleted stores/products.
    if (prefs.containsKey(_legacyKey)) {
      await prefs.remove(_legacyKey);
    }
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) {
      _mem = [];
      return [];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        _mem = [];
        return [];
      }
      _mem = decoded
          .whereType<Map>()
          .map((e) => FavoriteItem.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.favoritableId > 0)
          .toList();
      return List<FavoriteItem>.from(_mem!);
    } catch (_) {
      _mem = [];
      return [];
    }
  }

  Future<void> save(List<FavoriteItem> items) async {
    _mem = List<FavoriteItem>.from(items);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }
}
