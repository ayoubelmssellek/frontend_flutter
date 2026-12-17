import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/utils/whole_dirham.dart';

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
      scopeLine: promoScopeLine(
        promoScope,
        promoStoreName,
        amount: promoDiscount,
      ),
      appliesTo: appliesTo,
    );
  }
}

/// How much of this order's promo comes off one store. Other stores stay full.
double promoOffForStore({
  required String storeName,
  required String? promoScope,
  required String? promoStoreName,
  required double promoDiscount,
}) {
  if (promoScope != 'store' || promoDiscount <= 0.009) return 0;
  String norm(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  final store = norm(storeName);
  final promoStore = norm(promoStoreName ?? '');
  if (store.isEmpty || promoStore.isEmpty || store != promoStore) return 0;
  return promoDiscount;
}

String promoAppliesTo(String? scope, String? storeName) {
  final store = (storeName ?? '').trim();
  if (scope == 'store' && store.isNotEmpty) return store;
  if (scope == 'global') {
    return _tr('checkout.promo_all_products', 'All products');
  }
  return '';
}

/// Short client line: "-13 off Store Name". A global code adds no extra sentence.
String promoScopeLine(String? scope, String? storeName, {double amount = 0}) {
  final store = (storeName ?? '').trim();
  if (scope != 'store' || store.isEmpty) return '';
  final off = wholeDirham(amount);
  if (off <= 0) return store;
  return _tr('checkout.promo_off_store', '-$off off $store', {
    'amount': '$off',
    'store': store,
  });
}

/// Pay instruction at the bottom of one store on the driver order details page.
/// The amount stays left-to-right so Arabic does not flip the minus sign.
class StorePayPanel extends StatelessWidget {
  final double products;
  final double off;
  final String? code;

  const StorePayPanel({
    super.key,
    required this.products,
    required this.off,
    this.code,
  });

  @override
  Widget build(BuildContext context) {
    final pay = products - off < 0 ? 0.0 : products - off;
    final codeText = (code ?? '').trim();
    final productsText = products.mad;
    final offText = off.mad;
    final payText = pay.mad;
    final lang = context.locale.languageCode;
    final codeShown = '\u2066$codeText\u2069';
    final note = codeText.isEmpty
        ? _payStoreNotePlain(lang, productsText, offText)
        : _payStoreNote(lang, productsText, codeShown, offText);

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF7EE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF8FCB9F)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _payThisStore(context.locale.languageCode),
            textAlign: TextAlign.start,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF146B32),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '\u200E$payText MAD',
            style: const TextStyle(
              fontSize: 28,
              height: 1.1,
              fontWeight: FontWeight.w800,
              color: Color(0xFF146B32),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            note,
            textAlign: TextAlign.start,
            style: const TextStyle(
              fontSize: 14,
              height: 1.35,
              fontWeight: FontWeight.w500,
              color: Color(0xFF1A1A1A),
            ),
          ),
        ],
      ),
    );
  }
}

String _payThisStore(String lang) {
  switch (lang) {
    case 'ar':
      return 'ادفع لهذا المتجر';
    case 'fr':
      return 'À payer à ce magasin';
    default:
      return 'Pay this store';
  }
}

String _payStoreNote(String lang, String products, String code, String off) {
  switch (lang) {
    case 'ar':
      return 'منتجات هذا المتجر $products درهم. الكود $code يخصم $off درهم من هذا المتجر فقط.';
    case 'fr':
      return 'Les produits de ce magasin font $products MAD. Le code $code retire $off sur ce magasin seulement.';
    default:
      return 'This store\'s products are $products MAD. Code $code takes $off off this store only.';
  }
}

String _payStoreNotePlain(String lang, String products, String off) {
  switch (lang) {
    case 'ar':
      return 'منتجات هذا المتجر $products درهم. الخصم $off درهم على هذا المتجر فقط.';
    case 'fr':
      return 'Les produits de ce magasin font $products MAD. La promo retire $off sur ce magasin seulement.';
    default:
      return 'This store\'s products are $products MAD. The promo takes $off off this store only.';
  }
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
