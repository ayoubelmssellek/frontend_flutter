import 'package:easy_localization/easy_localization.dart';

/// Grocery budget products (meat, produce, etc.): customer picks a MAD budget.
bool productIsVariablePrice(Map<String, dynamic>? product) {
  if (product == null) return false;
  final raw = product['is_variable_price'];
  if (raw is bool && raw) return true;
  final s = raw?.toString().toLowerCase().trim();
  if (s == '1' || s == 'true' || s == 'yes') return true;

  // Fallback: prepaid budget snapshot on the line.
  final budget = double.tryParse(
        (product['budget_amount'] ?? '').toString(),
      ) ??
      0;
  if (budget > 0 &&
      (product.containsKey('budget_amount') ||
          product['is_variable_price'] == true)) {
    return true;
  }
  return false;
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

/// Dashboard-configured chips for a non-priced product (exactly 0–3 amounts).
List<double> productBudgetPresets(Map<String, dynamic>? product) {
  final raw = product?['budget_presets'];
  if (raw is! List) return const [];
  final out = <double>[];
  for (final v in raw) {
    final n = double.tryParse(v?.toString() ?? '');
    if (n != null && n > 0) out.add(n);
  }
  return out;
}

/// Common market price per unit (e.g. MAD/kg) for estimate only — not the charged price.
double? productTypicalUnitPrice(Map<String, dynamic>? product) {
  if (product == null) return null;
  final raw = product['typical_unit_price'] ??
      (productIsVariablePrice(product) ? product['price'] : null);
  final n = double.tryParse(raw?.toString() ?? '');
  if (n == null || n <= 0) return null;
  return n;
}

/// Estimated quantity from budget ÷ typical unit price (e.g. 30 MAD / 10 MAD/kg → 3 kg).
double? estimateUnitsFromBudget(
  double budget, {
  Map<String, dynamic>? product,
  double? typicalUnitPrice,
}) {
  if (budget <= 0) return null;
  final rate = typicalUnitPrice ?? productTypicalUnitPrice(product);
  if (rate == null || rate <= 0) return null;
  return budget / rate;
}

String formatEstimatedUnits(
  double units, {
  String? unit,
}) {
  final u = (unit == null || unit.trim().isEmpty) ? 'kg' : unit.trim();
  final rounded = units >= 10
      ? units.round().toString()
      : (units == units.roundToDouble()
          ? units.toStringAsFixed(0)
          : units.toStringAsFixed(1));
  return '$rounded $u';
}

/// Catalog / modal badge — never “price by weight”.
String variablePriceLabel({String? unit}) {
  return _vpTr(
    'product_pricing.client_budget',
    'Client budget',
  );
}

String typicalUnitPriceLabel({
  required double price,
  String? unit,
}) {
  final currency = _vpTr('common.currency', 'DH');
  final u = (unit == null || unit.trim().isEmpty) ? 'kg' : unit.trim();
  final amount = price.toStringAsFixed(
    price.truncateToDouble() == price ? 0 : 2,
  );
  return _vpTr(
    'product_pricing.typical_unit_price',
    'Common price ≈ {amount} {currency}/{unit}',
  )
      .replaceAll('{amount}', amount)
      .replaceAll('{currency}', currency)
      .replaceAll('{unit}', u);
}

String budgetEstimateLabel({
  required double budget,
  required double estimatedUnits,
  String? unit,
}) {
  final qty = formatEstimatedUnits(estimatedUnits, unit: unit);
  return _vpTr(
    'product_pricing.budget_estimate',
    'Around {qty}',
  ).replaceAll('{qty}', qty);
}

String budgetAmountLabel(double amount) {
  final currency = _vpTr('common.currency', 'DH');
  return '${amount.toStringAsFixed(amount.truncateToDouble() == amount ? 0 : 2)} $currency';
}

/// Cart / checkout line label for a prepaid budget.
String formatBudgetLineLabel(Map<String, dynamic>? item) {
  final amount = double.tryParse(
        (item?['budget_amount'] ?? item?['price'])?.toString() ?? '',
      ) ??
      0;
  final name =
      item?['product_name']?.toString() ?? item?['name']?.toString() ?? '';
  final currency = _vpTr('common.currency', 'DH');
  final budget = amount.toStringAsFixed(
    amount.truncateToDouble() == amount ? 0 : 2,
  );
  if (name.isEmpty) {
    return _vpTr(
      'product_pricing.budget_only',
      'Client budget: {amount} {currency}',
    )
        .replaceAll('{amount}', budget)
        .replaceAll('{currency}', currency);
  }
  return _vpTr(
    'product_pricing.budget_for_product',
    '{amount} {currency} · {name}',
  )
      .replaceAll('{amount}', budget)
      .replaceAll('{currency}', currency)
      .replaceAll('{name}', name);
}

/// Stepper / cart label: "Quantity" vs budget amount (always 1 for budget lines).
String productAmountLabel(Map<String, dynamic>? product) {
  if (!productIsVariablePrice(product)) {
    return _vpTr('product_modal.quantity', 'Quantity');
  }
  return _vpTr('product_pricing.client_budget', 'Client budget');
}

/// Display value next to +/- : "2" or budget amount.
String formatProductAmount(num amount, Map<String, dynamic>? product) {
  final n = amount is int ? amount : amount.round();
  if (!productIsVariablePrice(product)) return '$n';
  return budgetAmountLabel(amount.toDouble());
}

/// Qty label on order lines.
/// Fixed price → "2x". Prepaid budget → empty (amount is the line total only).
String formatOrderQty(
  num quantity, {
  bool isVariablePrice = false,
  String? unit,
  double? budgetAmount,
}) {
  if (!isVariablePrice) return '${quantity.round()}x';
  // Never show "1 kg" / weight — this is a prepaid MAD budget.
  return '';
}

/// Secondary line under product name on order UIs (driver + client).
/// Amount is shown once as the line total — do not repeat MAD here.
String formatOrderBudgetHint({
  required bool isVariablePrice,
  double? budgetAmount,
}) {
  if (!isVariablePrice) return '';
  return _vpTr('product_pricing.client_budget', 'Client budget');
}

String _vpTr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}
