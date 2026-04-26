import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/delivery/delivery_profile_widgets/delivery_profile_state.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/repositories/delivery_repository.dart';
import '../models/order_model.dart';
import '../models/delivery_driver_model.dart';
import '../core/api_client.dart';

// Repository Provider
final deliveryRepositoryProvider = Provider<DeliveryRepository>((ref) {
  return DeliveryRepository(dio: ApiClient.dio);
});

// Delivery Drivers Provider
final deliveryDriversProvider = StateNotifierProvider<DeliveryDriversNotifier, AsyncValue<List<DeliveryDriver>>>((ref) {
  final notifier = DeliveryDriversNotifier(ref);
  WidgetsBinding.instance.addPostFrameCallback((_) {
    notifier.loadDeliveryDrivers();
  });
  return notifier;
});

class DeliveryDriversNotifier extends StateNotifier<AsyncValue<List<DeliveryDriver>>> {
  final Ref ref;
  
  DeliveryDriversNotifier(this.ref) : super(const AsyncValue.loading());

  Future<void> loadDeliveryDrivers() async {
    state = const AsyncValue.loading();
    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      debugPrint('deliveryDriversProvider => GET /drivers start');
      final result = await deliveryRepo.getDeliveryDrivers(); // Returns Map
      
      if (result['success'] == true) {
        final dynamic data = result['data'];
        if (data is List) {
          final drivers = data.cast<DeliveryDriver>();
          debugPrint('deliveryDriversProvider => GET /drivers success count=${drivers.length}');
          state = AsyncValue.data(drivers);
        } else {
          // If data is not a List, use empty list
          debugPrint('deliveryDriversProvider => GET /drivers success but invalid list payload');
          state = AsyncValue.data([]);
        }
      } else {
        // Repository returned error
        final errorKey = result['error_key']?.toString() ?? 'error.unknown';
        debugPrint('deliveryDriversProvider => GET /drivers failed error_key=$errorKey');
        state = AsyncValue.error(errorKey, StackTrace.current);
      }
    } catch (e, stack) {
      debugPrint('deliveryDriversProvider => GET /drivers exception=$e');
      state = AsyncValue.error(e.toString(), stack);
    }
  }

  Future<void> refreshDeliveryDrivers() async {
    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      debugPrint('deliveryDriversProvider => GET /drivers refresh start');
      final result = await deliveryRepo.getDeliveryDrivers(); // Returns Map
      
      if (result['success'] == true) {
        final dynamic data = result['data'];
        if (data is List) {
          final drivers = data.cast<DeliveryDriver>();
          debugPrint('deliveryDriversProvider => GET /drivers refresh success count=${drivers.length}');
          state = AsyncValue.data(drivers);
        } else {
          debugPrint('deliveryDriversProvider => GET /drivers refresh invalid list payload');
          state = AsyncValue.data([]);
        }
      } else {
        // Keep current data on refresh error
        // Don't change state if refresh fails
        debugPrint('deliveryDriversProvider => GET /drivers refresh failed error_key=${result['error_key']}');
     }
    } catch (e) {
      // Keep current data on refresh error
      // Don't update state on refresh error
      debugPrint('deliveryDriversProvider => GET /drivers refresh exception=$e');
    }
  }
}

// Order Providers
final availableOrdersProvider = StateProvider<List<Order>>((ref) => []);
final myOrdersProvider = StateProvider<List<Order>>((ref) => []);

// Delivery Status Providers
enum DeliveryManStatus { online, offline, busy }
final deliveryManStatusProvider = StateProvider<DeliveryManStatus>((ref) => DeliveryManStatus.offline);

final driverCommentsProvider =
    FutureProvider.family<Map<String, dynamic>, int>((ref, driverId) async {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      final result = await deliveryRepo
          .getDriverComments(driverId)
          .timeout(
            const Duration(seconds: 12),
            onTimeout: () => {
              'success': false,
              'error_key': 'error.request_timeout',
              'driver_id': driverId,
              'comments': <dynamic>[],
              'rating_breakdown': <dynamic>[],
            },
          );

      debugPrint(
        'driverCommentsProvider => driverId=$driverId success=${result['success']} comments=${(result['comments'] as List?)?.length ?? 0}',
      );

      return result;
    });

// Current User ID Provider (for backend calls that need user ID)
final currentDeliveryManIdProvider = StateProvider<int?>((ref) {
  final userData = ref.watch(currentUserProvider);
  
  return userData.when(
    data: (data) {
      if (data['success'] == true && data['id'] != null) {
        final userId = data['id'] as int;
        return userId;
      }
      return null;
    },
    loading: () {
      return null;
    },
    error: (error, stack) {
      return null;
    },
  );
});

final updateDeliveryProfileProvider = FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((ref, profileData) async {  
  try {
    final authRepo = ref.read(authRepositoryProvider);
    
    final name = profileData['name'] as String;
    final avatar = profileData['avatar'] as File?;
    
    final result = await authRepo.updateDeliveryProfile(
      name: name,
      avatar: avatar,
    );
    
    if (result['success'] == true && result['data'] != null) {
      final currentState = ref.read(deliveryProfileStateProvider);
      if (currentState.userData != null) {
        final newUserData = Map<String, dynamic>.from(result['data']);
        final updatedUserData = {...currentState.userData!, ...newUserData};
        ref.read(deliveryProfileStateProvider.notifier).updateUserData(updatedUserData);
      } else {
        ref.read(deliveryProfileStateProvider.notifier).updateUserData(Map<String, dynamic>.from(result['data']));
      }
    }
    
    return result;
    
  } on SocketException {
    return {
      'success': false,
      'error_key': 'error.no_internet',
    };
  } catch (e) {
    return {
      'success': false,
      'error_key': 'error.unknown',
    };
  }
});