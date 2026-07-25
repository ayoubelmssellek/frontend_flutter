import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/pages/delivery/delivery_profile_widgets/delivery_profile_state.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/repositories/delivery_repository.dart';
import 'package:food_app/services/delivery/delivery_driver_id_resolver.dart';
import 'package:food_app/services/home_feed_cache.dart';
import 'package:food_app/services/order_chat_local_store.dart';
import '../models/order_model.dart';
import '../models/delivery_driver_model.dart';
import '../core/api_client.dart';

// Repository Provider
final deliveryRepositoryProvider = Provider<DeliveryRepository>((ref) {
  return DeliveryRepository(dio: ApiClient.dio);
});

// Delivery Drivers Provider
final deliveryDriversProvider =
    StateNotifierProvider<
      DeliveryDriversNotifier,
      AsyncValue<List<DeliveryDriver>>
    >((ref) {
      return DeliveryDriversNotifier(ref);
    });

class DeliveryDriversNotifier
    extends StateNotifier<AsyncValue<List<DeliveryDriver>>> {
  final Ref ref;
  bool _hasAttemptedInitialLoad = false;

  DeliveryDriversNotifier(this.ref) : super(const AsyncValue.loading());

  Future<void> ensureLoaded() async {
    if (_hasAttemptedInitialLoad) return;
    _hasAttemptedInitialLoad = true;
    await loadDeliveryDrivers();
  }

  Future<void> loadDeliveryDrivers({bool forceRefresh = false}) async {
    List<DeliveryDriver> cachedDrivers = const [];

    if (!forceRefresh) {
      final cached = await HomeFeedCache.read(
        HomeFeedCache.driversKey,
        ttl: HomeFeedCache.driversTtl,
      );
      if (cached != null && cached.data is List) {
        cachedDrivers = (cached.data as List)
            .whereType<Map>()
            .map(
              (item) =>
                  DeliveryDriver.fromJson(Map<String, dynamic>.from(item)),
            )
            .toList();

        if (cachedDrivers.isNotEmpty) {
          state = AsyncValue.data(cachedDrivers);
          if (!cached.isStale) {
            return;
          }
        }
      }
    }

    if (cachedDrivers.isEmpty) {
      state = const AsyncValue.loading();
    }

    try {
      final deliveryRepo = ref.read(deliveryRepositoryProvider);
      final result = await deliveryRepo.getDeliveryDrivers(); // Returns Map

      if (result['success'] == true) {
        final dynamic data = result['data'];
        if (data is List) {
          final drivers = data.cast<DeliveryDriver>();
          state = AsyncValue.data(drivers);
          await HomeFeedCache.write(
            HomeFeedCache.driversKey,
            drivers.map((driver) => driver.toJson()).toList(),
          );
        } else {
          // If data is not a List, use empty list
          state = AsyncValue.data([]);
          await HomeFeedCache.write(
            HomeFeedCache.driversKey,
            <Map<String, dynamic>>[],
          );
        }
      } else {
        // Repository returned error
        final errorKey = result['error_key']?.toString() ?? 'error.unknown';
        if (cachedDrivers.isEmpty) {
          state = AsyncValue.error(errorKey, StackTrace.current);
        }
      }
    } catch (e, stack) {
      if (cachedDrivers.isEmpty) {
        state = AsyncValue.error(e.toString(), stack);
      }
    }
  }

  Future<void> refreshDeliveryDrivers() async {
    _hasAttemptedInitialLoad = true;
    try {
      await loadDeliveryDrivers(forceRefresh: true);
    } catch (e) {}
  }
}

// Order Providers
final availableOrdersProvider = StateProvider<List<Order>>((ref) => []);

/// Driver "my orders" inbox — hydrate from disk so Messages opens instantly.
final myOrdersProvider =
    StateNotifierProvider<MyOrdersNotifier, List<Order>>((ref) {
  return MyOrdersNotifier();
});

class MyOrdersNotifier extends StateNotifier<List<Order>> {
  MyOrdersNotifier()
      : super(OrderChatLocalStore.instance.peekDriverMine() ?? const []) {
    unawaited(ensureHydrated());
  }

  final _store = OrderChatLocalStore.instance;
  Future<void>? _hydrateFuture;

  /// Disk → memory before first Messages paint (client chat parity).
  Future<void> ensureHydrated() {
    return _hydrateFuture ??= _hydrateFromCache();
  }

  Future<void> _hydrateFromCache() async {
    final cached = await _store.loadDriverMine();
    if (cached.isEmpty) return;
    if (state.isNotEmpty) return;
    // Apply without re-writing prefs (already on disk).
    super.state = cached;
  }

  /// Compatible with former StateController.update API.
  void update(List<Order> Function(List<Order> state) cb) {
    state = cb(state);
  }

  @override
  set state(List<Order> value) {
    super.state = value;
    unawaited(_store.saveDriverMine(value));
  }
}

final myOrdersReloadTickProvider = StateProvider<int>((ref) => 0);

/// Increment when the driver opens the My orders tab (lazy load).
final myOrdersLoadRequestProvider = StateProvider<int>((ref) => 0);

/// True after driver or delivery-admin home finishes profile + available-orders prefetch.
final deliveryOrdersBootstrappedProvider = StateProvider<bool>((ref) => false);

// Delivery Status Providers
enum DeliveryManStatus { online, offline, busy }

final deliveryManStatusProvider = StateProvider<DeliveryManStatus>(
  (ref) => DeliveryManStatus.offline,
);

final driverCommentsProvider = FutureProvider.family<Map<String, dynamic>, int>(
  (ref, driverId) async {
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

    return result;
  },
);

// Current User ID Provider (for backend calls that need user ID)
final currentDeliveryManIdProvider = StateProvider<int?>((ref) {
  final userData = ref.watch(currentUserProvider);

  return userData.when(
    data: (data) {
      if (data['success'] == true) {
        final userDataMap = data['data'] as Map<String, dynamic>?;
        return DeliveryDriverIdResolver.fromUserData(userDataMap);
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

final updateDeliveryProfileProvider =
    FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((
      ref,
      profileData,
    ) async {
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
            ref
                .read(deliveryProfileStateProvider.notifier)
                .updateUserData(updatedUserData);
          } else {
            ref
                .read(deliveryProfileStateProvider.notifier)
                .updateUserData(Map<String, dynamic>.from(result['data']));
          }
        }

        return result;
      } on SocketException {
        return {'success': false, 'error_key': 'error.no_internet'};
      } catch (e) {
        return {'success': false, 'error_key': 'error.unknown'};
      }
    });
