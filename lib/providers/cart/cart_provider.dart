// lib/providers/cart/cart_provider.dart
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/cart/services/cart_service.dart';

final cartServiceProvider = ChangeNotifierProvider<CartService>((ref) {
  final service = CartService();
  // Start load immediately so hot restart / first open see cart ASAP.
  unawaited(service.ensureInitialized());
  return service;
});
