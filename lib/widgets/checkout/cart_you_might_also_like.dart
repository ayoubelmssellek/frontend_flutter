import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/providers/cart/cart_complementary_provider.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/cart_complementary.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/widgets/bussness_profile/market_catalog.dart';
import 'package:shimmer/shimmer.dart';

String _tr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

bool _hasOffer(Map<String, dynamic> product) {
  final flag = product['has_offer'];
  if (flag is bool) return flag;
  if (flag is num) return flag != 0;
  if (flag is String) {
    final n = flag.toLowerCase().trim();
    return n == '1' || n == 'true' || n == 'yes';
  }
  final discount =
      double.tryParse(product['discount_amount']?.toString() ?? '0') ?? 0;
  return discount > 0;
}

/// Checkout step 1 — complementary products from shops already in the cart.
class CartYouMightAlsoLike extends ConsumerWidget {
  const CartYouMightAlsoLike({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(cartComplementaryPrefetchBinderProvider);
    final async = ref.watch(cartComplementarySuggestionsProvider);

    // First load only — never flash a spinner on refresh.
    if (async.isLoading && !async.hasValue) {
      return const _SuggestionsSkeleton();
    }

    final suggestions = async.valueOrNull ?? const <CartSuggestion>[];
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return _SuggestionsSection(suggestions: suggestions);
  }
}

class _SuggestionsSection extends StatelessWidget {
  const _SuggestionsSection({required this.suggestions});

  final List<CartSuggestion> suggestions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _tr('cart.you_might_also_like', 'You might also like'),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: suggestions.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 12,
              childAspectRatio: 0.68,
            ),
            itemBuilder: (context, index) {
              final s = suggestions[index];
              final showOffer =
                  _hasOffer(s.product) && !productIsVariablePrice(s.product);
              return MarketProductTile(
                product: s.product,
                shop: s.shop,
                compact: false,
                allowWhenClosed: true,
                promoLabel: showOffer
                    ? _tr('cart.on_offer', 'On offer')
                    : null,
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SuggestionsSkeleton extends StatelessWidget {
  const _SuggestionsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Shimmer.fromColors(
            baseColor: const Color(0xFFE0E0E0),
            highlightColor: const Color(0xFFF5F5F5),
            child: Container(
              width: 190,
              height: 22,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          const SizedBox(height: 12),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: 4,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 12,
              childAspectRatio: 0.68,
            ),
            itemBuilder: (_, __) => const _ProductTileSkeleton(),
          ),
        ],
      ),
    );
  }
}

class _ProductTileSkeleton extends StatelessWidget {
  const _ProductTileSkeleton();

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: const Color(0xFFE0E0E0),
      highlightColor: const Color(0xFFF5F5F5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            height: 14,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            height: 12,
            width: 72,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}
