import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/cart/step1_delivery_details_page.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/services/analytics_service.dart';

/// Cart → checkout (fixed + prepaid budget lines).
Future<void> openCartCheckoutOrWeighableRequest(
  BuildContext context,
  WidgetRef ref,
) async {
  final cart = ref.read(cartServiceProvider);
  await cart.ensureInitialized();
  if (!context.mounted) return;

  AppAnalytics.checkoutStart(
    itemCount: cart.totalItems,
    cartValue: cart.subtotal,
    shopCount: cart.groupedFixedCartItems.length,
  );

  await Navigator.push<void>(
    context,
    MaterialPageRoute<void>(
      builder: (_) => const Step1DeliveryDetailsPage(),
    ),
  );
}
