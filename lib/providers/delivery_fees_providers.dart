import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/delivery_fees_repository.dart';

/// Repository Provider
final deliveryFeesRepositoryProvider = Provider((ref) => DeliveryFeesRepository());

/// Get Delivery Fees Provider
final deliveryFeesProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final feesRepo = ref.read(deliveryFeesRepositoryProvider);
  return await feesRepo.getDeliveryFees();
});

/// Function to manually refresh delivery fees
void refreshDeliveryFees(WidgetRef ref) {
  ref.invalidate(deliveryFeesProvider);
}

/// Helper to get delivery fee with fallback to defaults
double getDeliveryFee(AsyncValue<Map<String, dynamic>> feesAsync, int numberOfShops) {
  return feesAsync.when(
    data: (result) {
      if (result['success'] == true && result['data'] != null) {
        final data = result['data'];
        
        // Get base delivery fee
        final baseDeliveryFee = (data['base_delivery_fee'] ?? 10.0).toDouble();
        
        if (numberOfShops > 1) {
          // Get additional shop fee
          final additionalShopFee = (data['additional_shop_fee'] ?? 3.0).toDouble();
          return baseDeliveryFee + additionalShopFee;
        }
        
        return baseDeliveryFee;
      }
      
      // Fallback to hardcoded values if API fails
      return numberOfShops > 1 ? 13.0 : 10.0;
    },
    loading: () {
      // Use defaults while loading
      return numberOfShops > 1 ? 13.0 : 10.0;
    },
    error: (error, stack) {
      // Use defaults on error
      return numberOfShops > 1 ? 13.0 : 10.0;
    },
  );
}

/// Helper to get service fee with fallback to default
double getServiceFee(AsyncValue<Map<String, dynamic>> feesAsync) {
  return feesAsync.when(
    data: (result) {
      if (result['success'] == true && result['data'] != null) {
        final data = result['data'];
        return (data['service_fee'] ?? 1.0).toDouble();
      }
      
      // Fallback to hardcoded value if API fails
      return 1.0;
    },
    loading: () => 1.0, // Use default while loading
    error: (error, stack) => 1.0, // Use default on error
  );
}