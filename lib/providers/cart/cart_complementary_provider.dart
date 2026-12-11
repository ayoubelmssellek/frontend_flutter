import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/repositories/cart_suggestions_repository.dart';
import 'package:food_app/utils/cart_complementary.dart';

final cartSuggestionsRepositoryProvider = Provider<CartSuggestionsRepository>(
  (ref) => CartSuggestionsRepository(),
);

/// Co-purchase suggestions for checkout step 1 ("You might also like").
final cartComplementarySuggestionsProvider = AsyncNotifierProvider<
    CartComplementarySuggestionsNotifier, List<CartSuggestion>>(
  CartComplementarySuggestionsNotifier.new,
);

class CartComplementarySuggestionsNotifier
    extends AsyncNotifier<List<CartSuggestion>> {
  @override
  Future<List<CartSuggestion>> build() {
    // Keep the list from the add-to-cart prefetch until checkout opens.
    ref.keepAlive();
    return _fetch();
  }

  /// Reload without flashing a spinner when we already have rows.
  Future<void> reload() async {
    final previous = state.valueOrNull;
    if (previous == null) {
      state = const AsyncLoading();
    }
    state = await AsyncValue.guard(_fetch);
  }

  Future<List<CartSuggestion>> _fetch() async {
    final cart = ref.read(cartServiceProvider);
    await cart.ensureInitialized();

    final lines = <Map<String, int>>[];
    for (final item in cart.cartItems.values) {
      if ((item['item_type']?.toString() ?? '') == 'pack') continue;
      final productId = int.tryParse(item['id']?.toString() ?? '');
      final shopId = int.tryParse(item['business_owner_id']?.toString() ?? '');
      if (productId == null || shopId == null || productId < 1 || shopId < 1) {
        continue;
      }
      lines.add({'product_id': productId, 'business_owner_id': shopId});
    }
    if (lines.isEmpty) return const [];

    final result = await ref
        .read(cartSuggestionsRepositoryProvider)
        .fetchComplementary(items: lines, limit: 8);
    if (result['success'] != true || result['data'] is! List) {
      return const [];
    }

    final out = <CartSuggestion>[];
    for (final row in result['data'] as List) {
      if (row is! Map) continue;
      final productRaw = row['product'];
      final shopRaw = row['shop'];
      if (productRaw is! Map || shopRaw is! Map) continue;
      final product = Map<String, dynamic>.from(productRaw);
      final shop = Shop.fromJson(Map<String, dynamic>.from(shopRaw));
      if (shop.id == 0) continue;
      out.add(
        CartSuggestion(
          product: product,
          shop: shop,
          score: (row['score'] as num?)?.toInt() ?? 0,
          source: row['source']?.toString() ?? 'co_purchase',
        ),
      );
    }
    return out;
  }
}

/// Warm `/cart/suggestions` while the user is still in a store adding items.
Future<void> prefetchCartComplementarySuggestions(Ref ref) async {
  try {
    await ref
        .read(cartComplementarySuggestionsProvider.notifier)
        .reload();
  } catch (_) {}
}

/// Keep alive: listen to cart mutations and debounced-prefetch suggestions.
final cartComplementaryPrefetchBinderProvider = Provider<void>((ref) {
  final service = ref.read(cartServiceProvider);
  Timer? debounce;
  void onCartChanged() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 450), () {
      unawaited(prefetchCartComplementarySuggestions(ref));
    });
  }

  service.addListener(onCartChanged);
  ref.onDispose(() {
    service.removeListener(onCartChanged);
    debounce?.cancel();
  });
});
