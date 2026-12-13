import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/order_model.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/tracking_provider.dart';
import 'package:food_app/repositories/delivery_repository.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/delivery/delivery_driver_id_resolver.dart';

/// Prefetches driver session data so the delivery home shows once, not in stages.
class DeliveryOrdersBootstrap {
  DeliveryOrdersBootstrap._();

  static void applyDriverSessionFromProfile(
    Ref ref,
    Map<String, dynamic> userResult,
  ) {
    final userDataMap = userResult['data'] as Map<String, dynamic>?;
    if (userDataMap == null) return;

    final resolvedDriverId = DeliveryDriverIdResolver.fromUserData(userDataMap);
    if (resolvedDriverId != null) {
      ref.read(currentDeliveryManIdProvider.notifier).state = resolvedDriverId;
    }

    final deliveryDriver = userDataMap['delivery_driver'];
    if (deliveryDriver is Map) {
      final isActive = deliveryDriver['is_active'] == 1;
      ref.read(deliveryManStatusProvider.notifier).state = isActive
          ? DeliveryManStatus.online
          : DeliveryManStatus.offline;
      if (!isActive) {
        ref
            .read(trackingControllerProvider.notifier)
            .pauseTrackingTemporarily(clearRemote: true, privacyReason: 'offline');
      }
    }
  }

  /// Available orders only — [MyOrdersPage] loads when the driver opens that tab.
  static Future<void> prefetchOrders(Ref ref) async {
    final repo = ref.read(deliveryRepositoryProvider);
    await Future.wait([
      _prefetchAvailableOrders(ref, repo),
      _prefetchOpenServiceRequests(ref),
    ]);
  }

  static Future<void> _prefetchOpenServiceRequests(Ref ref) async {
    try {
      await ref.read(openServiceRequestsProvider.notifier).load();
    } catch (_) {}
  }

  static Future<void> _prefetchAvailableOrders(
    Ref ref,
    DeliveryRepository repo,
  ) async {
    try {
      final result = await repo.getAvailableOrders();
      if (result['success'] != true) return;

      final dynamic data = result['data'];
      if (data is List<Order>) {
        ref.read(availableOrdersProvider.notifier).state = data
            .where((order) => order.status != OrderStatus.accepted)
            .toList();
      } else {
        ref.read(availableOrdersProvider.notifier).state = [];
      }
    } catch (_) {}
  }
}
