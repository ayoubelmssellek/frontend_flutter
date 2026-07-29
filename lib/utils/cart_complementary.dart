import 'package:food_app/models/shop_model.dart';

/// One complementary product suggestion for checkout step 1.
class CartSuggestion {
  const CartSuggestion({
    required this.product,
    required this.shop,
    required this.score,
    this.source = 'co_purchase',
  });

  final Map<String, dynamic> product;
  final Shop shop;
  final int score;
  final String source;
}
