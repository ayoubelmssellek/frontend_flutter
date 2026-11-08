import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/rating_repository.dart';
import 'package:food_app/services/home_bff_coordinator.dart';

/// Repository Provider
final ratingRepositoryProvider = Provider((ref) => RatingRepository());

/// Rate Driver or Owner Provider
final rateDriverOrOwnerProvider = FutureProvider.family<Map<String, dynamic>, RateParams>((ref, params) async {
  final ratingRepo = ref.read(ratingRepositoryProvider);
  return await ratingRepo.rateDriverOrOwner(
    driverId: params.driverId,
    ownerId: params.ownerId,
    orderId: params.orderId,
    rating: params.rating,
    comment: params.comment,
  );
});

class RateParams {
  final int? driverId;
  final int? ownerId;
  final int? orderId;
  final int rating;
  final String? comment;

  RateParams({
    this.driverId,
    this.ownerId,
    this.orderId,
    required this.rating,
    this.comment,
  });
}

/// ✅ Track rated orders (using order IDs instead of driver IDs)
final ratedOrdersProvider = StateProvider<Set<int>>((ref) => <int>{});

/// ✅ Refresh trigger for rating section
final refreshRatingSectionProvider = StateProvider<int>((ref) => 0);

/// Seeded by GET /home; cleared on [refreshRatingSection].
final homeLastOrderSeedProvider =
    StateProvider<Map<String, dynamic>?>((ref) => null);

/// Get Last Order for Rating Provider
final lastOrderForRatingProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  ref.watch(refreshRatingSectionProvider);
  final seeded = ref.read(homeLastOrderSeedProvider);
  if (seeded != null) {
    return seeded;
  }
  // Wait for /home prime instead of racing GET /client/last-order.
  if (HomeBffCoordinator.deferSideFetches) {
    return {
      'success': true,
      'data': null,
      'deferred': true,
    };
  }
  final ratingRepo = ref.read(ratingRepositoryProvider);
  return await ratingRepo.getLastOrderForRating();
});

/// Mark Order as Skipped Provider
final markOrderAsSkippedProvider = FutureProvider.family<Map<String, dynamic>, int>((ref, orderId) async {
  final ratingRepo = ref.read(ratingRepositoryProvider);
  return await ratingRepo.markOrderAsSkipped(orderId);
});

/// ✅ Last Order Data Provider - returns null while loading, null when no rating, data when has rating
final lastOrderDataProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  // Watch refresh trigger to force re-fetch
  ref.watch(refreshRatingSectionProvider);

  final lastOrderResult = await ref.watch(lastOrderForRatingProvider.future);

  if (lastOrderResult['success'] == true && lastOrderResult['data'] != null) {
    final data = lastOrderResult['data'];
    final orderId = data['order_id'];

    if (orderId != null) {
      final ratedOrders = ref.read(ratedOrdersProvider);
      final hasRated = ratedOrders.contains(orderId);

      if (!hasRated) {
        return data;
      }
    }
  }

  return null;
});

/// ✅ Check if there's a pending rating - derived from [lastOrderDataProvider] (no 2nd API call)
final hasPendingRatingProvider = FutureProvider<bool?>((ref) async {
  ref.watch(refreshRatingSectionProvider);
  final data = await ref.watch(lastOrderDataProvider.future);
  return data != null;
});

/// Helper function to mark order as rated and refresh
void markOrderAsRated(WidgetRef ref, int orderId) {
  final currentRatedOrders = ref.read(ratedOrdersProvider);
  ref.read(ratedOrdersProvider.notifier).state = {...currentRatedOrders, orderId};
  
  // Trigger refresh to hide the section immediately
  ref.read(homeLastOrderSeedProvider.notifier).state = null;
  ref.read(refreshRatingSectionProvider.notifier).state++;
}

/// Helper function to mark order as skipped and refresh
void markOrderAsSkipped(WidgetRef ref, int orderId) {
  final currentRatedOrders = ref.read(ratedOrdersProvider);
  ref.read(ratedOrdersProvider.notifier).state = {...currentRatedOrders, orderId};
  
  // Trigger refresh to hide the section immediately
  ref.read(homeLastOrderSeedProvider.notifier).state = null;
  ref.read(refreshRatingSectionProvider.notifier).state++;
}

/// Function to manually refresh rating section
void refreshRatingSection(WidgetRef ref) {
  ref.read(homeLastOrderSeedProvider.notifier).state = null;
  ref.invalidate(lastOrderForRatingProvider);
  ref.read(refreshRatingSectionProvider.notifier).state++;
}