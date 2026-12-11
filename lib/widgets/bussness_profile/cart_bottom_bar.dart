// lib/pages/restaurant_profile/widgets/cart_bottom_bar.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/pages/cart/cart_checkout_nav.dart';
import 'package:food_app/providers/cart/cart_complementary_provider.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/system_inset.dart';
import 'package:food_app/theme/app_text_styles.dart';
import 'package:food_app/utils/whole_dirham.dart';

class CartBottomBar extends ConsumerWidget {
  final Map<String, dynamic> shop;

  const CartBottomBar({super.key, required this.shop});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Warm "You might also like" while adding products in-store.
    ref.watch(cartComplementaryPrefetchBinderProvider);
    final cartService = ref.watch(cartServiceProvider);

    if (cartService.isEmpty) return const SizedBox.shrink();

    final totalItems = cartService.itemCount;
    final cartTotal = cartService.subtotal;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: AppColors.canvas,
        border: Border(top: BorderSide(color: AppColors.hairline)),
        boxShadow: [],
      ),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.only(bottom: systemNavInset(context)),
        child: ElevatedButton(
          onPressed: () => openCartCheckoutOrWeighableRequest(context, ref),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            elevation: 0,
            minimumSize: const Size(double.infinity, 48),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: AppTextStyles.button,
          ),
          child: Text(
            tr('cart_bottom_bar.view_cart', namedArgs: {
              'count': totalItems.toString(),
              'total': cartTotal.mad,
            }),
            style: AppTextStyles.button,
          ),
        ),
      ),
    );
  }
}
