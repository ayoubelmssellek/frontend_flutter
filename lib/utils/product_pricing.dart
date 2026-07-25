import 'package:easy_localization/easy_localization.dart';

/// Grocery weighables (tomatoes, etc.): no fixed MAD amount in the UI.
bool productIsVariablePrice(Map<String, dynamic>? product) {
  if (product == null) return false;
  final raw = product['is_variable_price'];
  if (raw is bool) return raw;
  final s = raw?.toString().toLowerCase().trim();
  return s == '1' || s == 'true' || s == 'yes';
}

String? productUnit(Map<String, dynamic>? product) {
  final u = product?['unit']?.toString().trim();
  if (u == null || u.isEmpty || u.toLowerCase() == 'null') return null;
  return u;
}

bool productUnitIsKg(Map<String, dynamic>? product) {
  final u = productUnit(product)?.toLowerCase();
  return u == null ||
      u == 'kg' ||
      u == 'kgs' ||
      u == 'كيلو' ||
      u == 'كغ' ||
      u == 'كلغ';
}

String variablePriceLabel({String? unit}) {
  final u = unit?.toLowerCase();
  if (u == null ||
      u == 'kg' ||
      u == 'kgs' ||
      u == 'كيلو' ||
      u == 'كغ' ||
      u == 'كلغ') {
    return _vpTr(
      'product_pricing.by_weight_kg',
      'Price by weight (kg)',
    );
  }
  return _vpTr('product_pricing.by_weight', 'Price by weight');
}

/// Stepper / cart label: "Quantity" vs "Kilograms (kg)".
String productAmountLabel(Map<String, dynamic>? product) {
  if (!productIsVariablePrice(product)) {
    return _vpTr('product_modal.quantity', 'Quantity');
  }
  if (productUnitIsKg(product)) {
    return _vpTr('product_modal.kilograms', 'Kilograms (kg)');
  }
  final unit = productUnit(product) ?? '';
  return _vpTr('product_modal.amount_unit', 'Amount ({unit})')
      .replaceAll('{unit}', unit);
}

/// Display value next to +/- : "2" or "2 kg".
String formatProductAmount(num amount, Map<String, dynamic>? product) {
  final n = amount is int ? amount : amount.round();
  if (!productIsVariablePrice(product)) return '$n';
  if (productUnitIsKg(product)) {
    return _vpTr(
      'product_modal.kg_value',
      '{n} kg',
    ).replaceAll('{n}', '$n');
  }
  final unit = productUnit(product) ?? '';
  return '$n $unit'.trim();
}

/// Qty label on order lines: "2x" or "2 kg" for weighables.
String formatOrderQty(
  num quantity, {
  bool isVariablePrice = false,
  String? unit,
}) {
  if (!isVariablePrice) return '${quantity.round()}x';
  return formatProductAmount(quantity, {
    'is_variable_price': true,
    'unit': unit ?? 'kg',
  });
}

String _vpTr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}
