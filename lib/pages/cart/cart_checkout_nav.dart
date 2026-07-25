import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/cart/step1_delivery_details_page.dart';
import 'package:food_app/pages/service_requests/create_service_request_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/theme/app_colors.dart';

/// Cart → checkout (priced) OR service request (no fixed price). Never mix.
Future<void> openCartCheckoutOrWeighableRequest(
  BuildContext context,
  WidgetRef ref,
) async {
  final cart = ref.read(cartServiceProvider);
  await cart.ensureInitialized();
  if (!context.mounted) return;
  if (cart.isEmpty) {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const Step1DeliveryDetailsPage(),
      ),
    );
    return;
  }

  // No fixed price → request flow only.
  if (cart.hasOnlyVariablePriceItems) {
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CreateServiceRequestPage(
          weighableCartItems: cart.variablePriceItems,
        ),
      ),
    );
    return;
  }

  // Mixed cart: block — do not open checkout with no-price items.
  if (cart.hasVariablePriceItems && cart.hasFixedPriceItems) {
    await showCannotMixPriceTypesDialog(context);
    return;
  }

  // Priced items only → checkout (no-price items never enter this path).
  await Navigator.push<void>(
    context,
    MaterialPageRoute<void>(
      builder: (_) => const Step1DeliveryDetailsPage(),
    ),
  );
}

/// Explains that priced and no-price items cannot share the same cart.
Future<void> showCannotMixPriceTypesDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(
        srTr(
          'cannot_mix_title',
          "Can't mix these items",
        ),
      ),
      content: Text(
        srTr(
          'cannot_mix_body',
          'You cannot mix products that have a price with products that have no price. '
          'Use checkout for priced items, or a driver request for items without a price — not both together.',
        ),
      ),
      actions: [
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
          onPressed: () => Navigator.pop(ctx),
          child: Text(srTr('continue', 'Continue')),
        ),
      ],
    ),
  );
}

/// Build the auto description for a weighable-product request.
String buildWeighableRequestDescription(List<Map<String, dynamic>> items) {
  final buf = StringBuffer();
  buf.writeln(
    srTr(
      'weighable_desc_header',
      'Buy these weighable items (price by kg after weighing):',
    ),
  );
  for (final item in items) {
    final name =
        item['product_name']?.toString() ?? item['name']?.toString() ?? 'Item';
    final qty = int.tryParse(item['quantity']?.toString() ?? '1') ?? 1;
    final unit = (item['unit']?.toString().trim().isNotEmpty == true)
        ? item['unit'].toString().trim()
        : 'kg';
    final store = item['restaurantName']?.toString().trim();
    final storeBit = (store != null && store.isNotEmpty)
        ? srTr(
            'weighable_desc_store',
            ' · {store}',
            namedArgs: {'store': store},
          )
        : '';
    buf.writeln(
      srTr(
        'weighable_desc_line',
        '• {name} — {qty} {unit}{store}',
        namedArgs: {
          'name': name,
          'qty': '$qty',
          'unit': unit,
          'store': storeBit,
        },
      ),
    );
  }
  return buf.toString().trim();
}
