// providers/admin_providers.dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/delivery_driver_stats_model.dart';
import 'package:food_app/models/delivery_man_model.dart';
import 'package:food_app/repositories/admin_repository.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return AdminRepository();
});

// Pending Delivery Men Provider
final pendingDeliveryMenProvider = FutureProvider<List<DeliveryMan>>((ref) async {
  final repo = ref.read(adminRepositoryProvider);
  final result = await repo.getPendingDeliveryMen();
  
  if (result['success'] == true) {
    final dynamic data = result['data'];
    if (data is List) {
      return data.cast<DeliveryMan>();
    }
    return [];
  } else {
    final errorKey = result['error_key']?.toString();
    throw errorKey ?? 'error.unknown';
  }
});

// Approved Delivery Men Provider
final approvedDeliveryMenProvider = FutureProvider<List<DeliveryMan>>((ref) async {
  final repo = ref.read(adminRepositoryProvider);
  final result = await repo.getApprovedDeliveryMen();
  
  if (result['success'] == true) {
    final dynamic data = result['data'];
    if (data is List) {
      return data.cast<DeliveryMan>();
    }
    return [];
  } else {
    final errorKey = result['error_key']?.toString();
    throw errorKey ?? 'error.unknown';
  }
});

// Update Delivery Driver Avg Rating Provider
final updateDeliveryDriverAvgRatingProvider = FutureProvider.family<
  Map<String, dynamic>,
  ({int driverId, double avgRating})
>((ref, params) async {
  final repo = ref.read(adminRepositoryProvider);
  return await repo.updateDeliveryDriverAvgRating(params.driverId, params.avgRating);
});

// Approve Delivery Man Provider
final approveDeliveryManProvider = FutureProvider.family<Map<String, dynamic>, int>((ref, deliveryManId) async {
  final repo = ref.read(adminRepositoryProvider);
  return await repo.approveDeliveryMan(deliveryManId);
});

// Reject Delivery Man Provider
final rejectDeliveryManProvider = FutureProvider.family<Map<String, dynamic>, int>((ref, deliveryManId) async {
  final repo = ref.read(adminRepositoryProvider);
  return await repo.rejectDeliveryMan(deliveryManId);
});

// Delivery Man Statistics Provider
final deliveryManStatsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final repo = ref.read(adminRepositoryProvider);
  return await repo.getDeliveryManStats();
});

// Delivery Driver Stats by ID Provider
final deliveryDriverStatsByIdProvider = FutureProvider.family<DeliveryDriverStats?, int>((ref, driverId) async {
  final repo = ref.read(adminRepositoryProvider);
  final result = await repo.getDeliveryDriverStatsById(driverId);

  if (result['success'] == true) {
    return result['data'] as DeliveryDriverStats;
  }

  throw result['error_key']?.toString() ?? 'error.unknown';
});

// Update Driver Status Provider
final updateDriverStatusProvider = FutureProvider.family<
  Map<String, dynamic>,
  ({int driverId, String status})
>((ref, params) async {
  final repo = ref.read(adminRepositoryProvider);
  return await repo.updateDriverStatus(params.driverId, params.status);
});

// StateNotifier for driver status management - updated for Map response
final driverStatusNotifierProvider = StateNotifierProvider.family<
  DriverStatusNotifier,
  AsyncValue<Map<String, dynamic>?>, // Changed from bool? to Map?
  int
>((ref, driverId) => DriverStatusNotifier(ref, driverId));

// Business Owners Operational Fields Provider
final businessOwnersOperationalFieldsProvider =
    FutureProvider<List<Map<String, dynamic>>>((ref) async {
  final repo = ref.read(adminRepositoryProvider);
  final result = await repo.getBusinessOwnerOperationalFields();
  if (result['success'] == true) {
    final raw = result['data'];
    if (raw is List) return raw.whereType<Map<String, dynamic>>().toList();
    return [];
  }
  throw result['error_key']?.toString() ?? 'error.unknown';
});

// Driver Reviews by ID Provider
final driverReviewsByIdProvider =
    FutureProvider.family<List<DriverReview>, int>((ref, driverId) async {
  final repo = ref.read(adminRepositoryProvider);
  final result = await repo.getDriverReviewsById(driverId);
  if (result['success'] == true) {
    final raw = result['data'];
    if (raw is List) return raw.cast<DriverReview>();
    return [];
  }
  throw result['error_key']?.toString() ?? 'error.unknown';
});

// Driver Comments by ID Provider
final driverCommentsByIdProvider =
    FutureProvider.family<List<DriverReview>, int>((ref, driverId) async {
  final repo = ref.read(adminRepositoryProvider);
  final result = await repo.getDriverCommentsById(driverId);
  if (result['success'] == true) {
    final raw = result['data'];
    if (raw is List) return raw.cast<DriverReview>();
    return [];
  }
  throw result['error_key']?.toString() ?? 'error.unknown';
});

class DriverStatusNotifier extends StateNotifier<AsyncValue<Map<String, dynamic>?>> {
  final Ref ref;
  final int driverId;
  
  DriverStatusNotifier(this.ref, this.driverId) : super(const AsyncValue.data(null));

  Future<void> updateStatus(String newStatus) async {
    state = const AsyncValue.loading();
    try {
      final result = await ref.read(updateDriverStatusProvider((
        driverId: driverId,
        status: newStatus,
      )).future);
      
      if (result['success'] == true) {
        state = AsyncValue.data(result);
        
        // Refresh the approved delivery men list
        ref.invalidate(approvedDeliveryMenProvider);
        
      } else {
        final errorKey = result['error_key']?.toString() ?? 'Failed to update status';
        state = AsyncValue.error(errorKey, StackTrace.current);
      }
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  void reset() {
    state = const AsyncValue.data(null);
  }
}

