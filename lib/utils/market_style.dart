/// Supermarket / grocery browse + Carrefour-style store profile.
library;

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
