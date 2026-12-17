import 'package:easy_localization/easy_localization.dart';

/// Product subtotal and promo amount shown on checkout, confirmation, and the driver card.
///
/// A promo is taken off products only. When the saved discount also includes
/// item offers, those stay inside the product subtotal so the promo line is
/// only the code.
class PromoPriceLines {
  final double subtotal;
  final double discount;
  final String scopeLine;
  final String appliesTo;

  const PromoPriceLines({
    required this.subtotal,
    required this.discount,
    required this.scopeLine,
    required this.appliesTo,
  });

  static PromoPriceLines of({
    required double subtotal,
    required double discountAmount,
    double promoDiscount = 0,
    String? promoScope,
    String? promoStoreName,
  }) {
    if (promoDiscount <= 0.009) {
      return PromoPriceLines(
        subtotal: subtotal,
        discount: discountAmount,
        scopeLine: '',
        appliesTo: '',
      );
    }
    final itemOffers = discountAmount - promoDiscount;
    final offers = itemOffers < 0 ? 0.0 : itemOffers;
    final net = subtotal - offers;
    final appliesTo = promoAppliesTo(promoScope, promoStoreName);
    return PromoPriceLines(
      subtotal: net < 0 ? 0 : net,
      discount: promoDiscount,
      scopeLine: promoScopeLine(promoScope, promoStoreName),
      appliesTo: appliesTo,
    );
  }
}

String promoAppliesTo(String? scope, String? storeName) {
  final store = (storeName ?? '').trim();
  if (scope == 'store' && store.isNotEmpty) return store;
  if (scope == 'global') {
    return _tr('checkout.promo_all_products', 'All products');
  }
  return '';
}

String promoScopeLine(String? scope, String? storeName) {
  final store = (storeName ?? '').trim();
  if (scope == 'store' && store.isNotEmpty) {
    return _tr('checkout.promo_on_store', 'On $store products only', {
      'store': store,
    });
  }
  if (scope == 'global') {
    return _tr(
      'checkout.promo_on_all_products',
      'On all products, not on delivery fees',
    );
  }
  return '';
}

String _tr(String key, String fallback, [Map<String, String>? namedArgs]) {
  try {
    final translation = namedArgs == null
        ? key.tr()
        : key.tr(namedArgs: namedArgs);
    if (translation.isEmpty || translation == key) {
      return fallback;
    }
    return translation;
  } catch (_) {
    return fallback;
  }
}
