import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/delivery_fees_repository.dart';

/// Repository Provider
final deliveryFeesRepositoryProvider = Provider(
  (ref) => DeliveryFeesRepository(),
);

/// Get Delivery Fees Provider
/// ✅ NO keepAlive - always fetches fresh data when watched
final deliveryFeesProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final feesRepo = ref.read(deliveryFeesRepositoryProvider);
  return await feesRepo.getDeliveryFees();
});

/// Function to manually refresh delivery fees
void refreshDeliveryFees(WidgetRef ref) {
  ref.invalidate(deliveryFeesProvider);
}

// ✅ FIXED: Extract actual fees from nested response
// API returns: {success, data: {success, data: {base_delivery_fee, ...}}}
// But we need:                              ^^^^ this part
Map<String, dynamic>? _extractFeesData(Map<String, dynamic> result) {
  if (result['success'] != true) return null;

  final outer = result['data'];
  if (outer == null) return null;

  // Case 1: Nested wrapper - result['data']['data'] has the fees
  if (outer is Map && outer['data'] != null && outer['data'] is Map) {
    return Map<String, dynamic>.from(outer['data'] as Map);
  }

  // Case 2: Flat - result['data'] already has the fees directly
  if (outer is Map && outer['base_delivery_fee'] != null) {
    return Map<String, dynamic>.from(outer as Map);
  }

  return null;
}

/// Helper to get delivery fee with fallback to defaults
double getDeliveryFee(
  AsyncValue<Map<String, dynamic>> feesAsync,
  int numberOfShops,
) {
  return feesAsync.when(
    data: (result) {
      final data = _extractFeesData(result);
      final base = (data?['base_delivery_fee'] ?? 10.0).toDouble();
      final additional = (data?['additional_shop_fee'] ?? 3.0).toDouble();
      if (numberOfShops <= 1) return base;
      return base + ((numberOfShops - 1) * additional);
    },
    loading: () {
      if (numberOfShops <= 1) return 10.0;
      return 10.0 + ((numberOfShops - 1) * 3.0);
    },
    error: (error, stack) {
      if (numberOfShops <= 1) return 10.0;
      return 10.0 + ((numberOfShops - 1) * 3.0);
    },
  );
}

/// Helper to get service fee with fallback to default
double getServiceFee(AsyncValue<Map<String, dynamic>> feesAsync) {
  return feesAsync.when(
    data: (result) {
      final data = _extractFeesData(result);
      if (data != null) {
        final fee = (data['service_fee'] ?? 1.0).toDouble();
        return fee;
      }
      return 1.0;
    },
    loading: () => 1.0,
    error: (error, stack) => 1.0,
  );
}
