/// Supermarket / grocery browse + Carrefour-style store profile.
library;

import 'package:food_app/models/shop_model.dart';

bool isMarketStyleBusinessType(String? name) {
  final n = (name ?? '').toLowerCase().trim();
  if (n.isEmpty) return false;
  const keys = [
    'supermarket',
    'super market',
    'grocery',
    'groceries',
    'carrefour',
    'marjane',
    'marche',
    'marché',
    'بقالة',
    'سوبر',
    'سوق',
  ];
  for (final k in keys) {
    if (n.contains(k)) return true;
  }
  // Loose "market" but not "supermarket" already covered — avoid matching
  // unrelated types like "marketing".
  if (RegExp(r'\bmarket\b').hasMatch(n)) return true;
  return false;
}

/// Prefer the branded grocery store; bare "Uniqque" is a weaker match.
bool isUniqqueMarketStoreName(String? name) {
  final n = (name ?? '').toLowerCase().trim();
  if (n.isEmpty || n.startsWith('__removed_')) return false;
  if (n.contains('uniqque market') || n.contains('unique market')) return true;
  if (n.contains('uniqque') && n.contains('market')) return true;
  if (n == 'uniqque' || n.startsWith('uniqque ')) return true;
  return false;
}

/// Higher = better match for the groceries home tile.
int uniqqueMarketNameScore(String? name) {
  final n = (name ?? '').toLowerCase().trim();
  if (n.isEmpty) return 0;
  if (n == 'uniqque market' || n == 'unique market') return 100;
  if (n.contains('uniqque market') || n.contains('unique market')) return 80;
  if (n.contains('uniqque') && n.contains('market')) return 60;
  if (n == 'uniqque' || n.startsWith('uniqque ')) return 20;
  return 0;
}

bool isUniqqueMarketStore(Shop shop) => isUniqqueMarketStoreName(shop.name);

/// The grocery type screen (`UniqqueMarketPage`) is the only store page
/// for this shop. Search and other store taps must not open `RestaurantProfile`.
bool shopUsesMarketHub(Shop shop) =>
    isUniqqueMarketStore(shop) || isMarketStyleBusinessType(shop.businessType);
