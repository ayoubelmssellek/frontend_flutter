import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How the client browses products in a store or the market.
enum ProductBrowseLayout {
  /// One product per row — the current store and market list.
  list,

  /// Two products per row.
  grid,
}

const _prefsKey = 'product_browse_layout';

/// Null until the client taps a layout button. Each screen then keeps
/// the layout it already uses. After a tap, that choice is saved and
/// used on every store and market product list until they change it.
final productBrowseLayoutProvider =
    StateNotifierProvider<ProductBrowseLayoutNotifier, ProductBrowseLayout?>(
  (ref) => ProductBrowseLayoutNotifier(),
);

class ProductBrowseLayoutNotifier extends StateNotifier<ProductBrowseLayout?> {
  ProductBrowseLayoutNotifier() : super(null) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == ProductBrowseLayout.grid.name) {
        state = ProductBrowseLayout.grid;
      } else if (raw == ProductBrowseLayout.list.name) {
        state = ProductBrowseLayout.list;
      }
    } catch (_) {}
  }

  Future<void> setLayout(ProductBrowseLayout layout) async {
    if (state == layout) return;
    state = layout;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, layout.name);
    } catch (_) {}
  }
}

ProductBrowseLayout resolveProductBrowseLayout(
  ProductBrowseLayout? saved, {
  required ProductBrowseLayout fallback,
}) {
  return saved ?? fallback;
}
