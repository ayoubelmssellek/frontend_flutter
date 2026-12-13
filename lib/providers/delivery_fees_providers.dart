import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/delivery_fees_repository.dart';
import 'package:food_app/utils/whole_dirham.dart';

/// Repository Provider
final deliveryFeesRepositoryProvider = Provider(
  (ref) => DeliveryFeesRepository(),
);

/// Get Delivery Fees Provider
final deliveryFeesProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final feesRepo = ref.read(deliveryFeesRepositoryProvider);
  return await feesRepo.getDeliveryFees();
});

class DeliveryFeeQuoteArgs {
  final double latitude;
  final double longitude;
  final List<int> businessOwnerIds;
  final List<int> variableBusinessOwnerIds;
  /// shop_id → budget item count (model E collect fee).
  final Map<int, int> variableItemCounts;

  DeliveryFeeQuoteArgs({
    required this.latitude,
    required this.longitude,
    required List<int> businessOwnerIds,
    List<int> variableBusinessOwnerIds = const [],
    Map<int, int> variableItemCounts = const {},
  })  : businessOwnerIds = (businessOwnerIds.toSet().toList()..sort()),
        variableBusinessOwnerIds =
            (variableBusinessOwnerIds.toSet().toList()..sort()),
        variableItemCounts = Map<int, int>.fromEntries(
          (variableItemCounts.entries.toList()
                ..sort((a, b) => a.key.compareTo(b.key)))
              .where((e) => e.key > 0 && e.value > 0)
              .map((e) => MapEntry(e.key, e.value)),
        );

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! DeliveryFeeQuoteArgs) return false;
    if (latitude != other.latitude || longitude != other.longitude) {
      return false;
    }
    if (businessOwnerIds.length != other.businessOwnerIds.length) return false;
    for (var i = 0; i < businessOwnerIds.length; i++) {
      if (businessOwnerIds[i] != other.businessOwnerIds[i]) return false;
    }
    if (variableBusinessOwnerIds.length !=
        other.variableBusinessOwnerIds.length) {
      return false;
    }
    for (var i = 0; i < variableBusinessOwnerIds.length; i++) {
      if (variableBusinessOwnerIds[i] != other.variableBusinessOwnerIds[i]) {
        return false;
      }
    }
    if (variableItemCounts.length != other.variableItemCounts.length) {
      return false;
    }
    for (final e in variableItemCounts.entries) {
      if (other.variableItemCounts[e.key] != e.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        latitude,
        longitude,
        Object.hashAll(businessOwnerIds),
        Object.hashAll(variableBusinessOwnerIds),
        Object.hashAll(
          variableItemCounts.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}

/// Last exact checkout quote. Survives leaving the review page so a new
/// kilometer request does not flash a different price while it loads.
final lastExactCheckoutFeesProvider =
    StateProvider<CheckoutFeeSnapshot?>((ref) => null);

/// Live quote from backend (same formula as order create).
/// Kept for the app session. A new request runs only when the drop-off,
/// the shop list, or the budget-item counts change.
final deliveryFeeQuoteProvider =
    FutureProvider.family<Map<String, dynamic>, DeliveryFeeQuoteArgs>((
      ref,
      args,
    ) async {
      final feesRepo = ref.read(deliveryFeesRepositoryProvider);
      return feesRepo.quoteDeliveryFees(
        latitude: args.latitude,
        longitude: args.longitude,
        businessOwnerIds: args.businessOwnerIds,
        variableBusinessOwnerIds: args.variableBusinessOwnerIds,
        variableItemCounts: args.variableItemCounts,
      );
    });

/// Function to manually refresh delivery fees (+ clear km quote cache).
void refreshDeliveryFees(WidgetRef ref) {
  ref.invalidate(deliveryFeesProvider);
  ref.invalidate(deliveryFeeQuoteProvider);
}

Map<String, dynamic>? _extractFeesData(Map<String, dynamic> result) {
  if (result['success'] != true) return null;

  final outer = result['data'];
  if (outer == null) return null;

  if (outer is Map && outer['data'] != null && outer['data'] is Map) {
    return Map<String, dynamic>.from(outer['data'] as Map);
  }

  if (outer is Map &&
      (outer['base_delivery_fee'] != null || outer['per_km_fee'] != null)) {
    return Map<String, dynamic>.from(outer);
  }

  return null;
}

/// Local mirror of backend formula (fallback when quote unavailable).
/// delivery = max(baseMin, km × perKm) + max(0, shops−1) × additional
/// Server-authoritative formula: max(base, (km / 0.5) × rate) + extra shops.
/// Dashboard `per_km_fee` = MAD per 500 m.
double computeDeliveryFee({
  required double baseMin,
  required double perKm,
  required double additionalShop,
  required int numberOfShops,
  required double distanceKm,
  double distanceUnitKm = 0.5,
}) {
  if (numberOfShops < 1) return 0.0;
  final units = distanceUnitKm > 0 ? (distanceKm / distanceUnitKm) : 0.0;
  final distanceComponent = units * perKm;
  final distanceOrBase = math.max(baseMin, distanceComponent);
  final extra =
      numberOfShops > 1 ? (numberOfShops - 1) * additionalShop : 0.0;
  return wholeDirham(distanceOrBase + extra).toDouble();
}

/// Helper to get delivery fee with fallback defaults (no distance → base min).
double getDeliveryFee(
  AsyncValue<Map<String, dynamic>> feesAsync,
  int numberOfShops, {
  double distanceKm = 0.0,
}) {
  return feesAsync.when(
    data: (result) {
      final data = _extractFeesData(result);
      final base = (data?['base_delivery_fee'] ?? 8.0).toDouble();
      final perKm = (data?['per_km_fee'] ?? 2.6).toDouble();
      final additional = (data?['additional_shop_fee'] ?? 3.0).toDouble();
      return computeDeliveryFee(
        baseMin: base,
        perKm: perKm,
        additionalShop: additional,
        numberOfShops: numberOfShops,
        distanceKm: distanceKm,
      );
    },
    loading: () => computeDeliveryFee(
      baseMin: 8.0,
      perKm: 2.6,
      additionalShop: 3.0,
      numberOfShops: numberOfShops,
      distanceKm: distanceKm,
    ),
    error: (error, stack) => computeDeliveryFee(
      baseMin: 8.0,
      perKm: 2.6,
      additionalShop: 3.0,
      numberOfShops: numberOfShops,
      distanceKm: distanceKm,
    ),
  );
}

/// Prefer server quote when available.
double resolveDeliveryFee({
  required AsyncValue<Map<String, dynamic>> feesAsync,
  required AsyncValue<Map<String, dynamic>>? quoteAsync,
  required int numberOfShops,
  double distanceKm = 0.0,
}) {
  return resolveCheckoutFees(
    feesAsync: feesAsync,
    quoteAsync: quoteAsync,
    numberOfShops: numberOfShops,
  ).deliveryFee;
}

double resolveServiceFee({
  required AsyncValue<Map<String, dynamic>> feesAsync,
  required AsyncValue<Map<String, dynamic>>? quoteAsync,
}) {
  return resolveCheckoutFees(
    feesAsync: feesAsync,
    quoteAsync: quoteAsync,
    numberOfShops: 1,
  ).serviceFee;
}

/// Full checkout pricing snapshot (Uber-style: exact vs estimate + why).
class CheckoutFeeSnapshot {
  const CheckoutFeeSnapshot({
    required this.deliveryFee,
    required this.serviceFee,
    this.collectFee = 0,
    required this.isLoading,
    required this.isExact,
    required this.needsAddress,
    this.distanceKm,
    this.baseDeliveryFee,
    this.perKmFee,
    this.variableCollectFee,
    this.feeSource,
    this.deliveryHintKey = 'price_breakdown.delivery_estimate',
    this.deliveryHintArgs,
  });

  final double deliveryFee;
  final double serviceFee;
  final double collectFee;
  final bool isLoading;
  final bool isExact;
  final bool needsAddress;
  final double? distanceKm;
  final double? baseDeliveryFee;
  final double? perKmFee;
  final double? variableCollectFee;
  final String? feeSource;
  final String deliveryHintKey;
  final Map<String, String>? deliveryHintArgs;

  double totalWith(double subtotal) =>
      subtotal + deliveryFee + serviceFee + collectFee;
}

CheckoutFeeSnapshot resolveCheckoutFees({
  required AsyncValue<Map<String, dynamic>> feesAsync,
  required AsyncValue<Map<String, dynamic>>? quoteAsync,
  required int numberOfShops,
  int variableShopCount = 0,
  Map<int, int> variableItemCounts = const {},
  CheckoutFeeSnapshot? previous,
}) {
  final dashboardDelivery = getDeliveryFee(feesAsync, numberOfShops);
  final dashboardService = getServiceFee(feesAsync);
  final feesData = feesAsync.whenOrNull(data: _extractFeesData);
  final baseFromConfig =
      (feesData?['base_delivery_fee'] as num?)?.toDouble();
  final perKmFromConfig = (feesData?['per_km_fee'] as num?)?.toDouble();
  final collectMin =
      (feesData?['variable_collect_min_fee'] as num?)?.toDouble() ?? 7.0;
  final collectBase =
      (feesData?['variable_collect_base_fee'] as num?)?.toDouble() ?? 5.0;
  final collectPerItem =
      (feesData?['variable_collect_per_item_fee'] as num?)?.toDouble() ?? 2.0;
  final collectMax =
      (feesData?['variable_collect_max_fee'] as num?)?.toDouble() ?? 20.0;
  final legacyCollectRate =
      (feesData?['variable_collect_fee'] as num?)?.toDouble() ?? 0.0;

  double estimateCollect() {
    final counts = Map<int, int>.from(variableItemCounts);
    if (counts.isEmpty && variableShopCount > 0) {
      // Legacy fallback: one item per shop that has budget lines.
      for (var i = 0; i < variableShopCount; i++) {
        counts[i + 1] = 1;
      }
    }
    if (counts.isEmpty) return 0.0;
    // Prefer model E when dashboard rates exist; else legacy flat × shops.
    final hasE =
        feesData?['variable_collect_min_fee'] != null ||
        feesData?['variable_collect_base_fee'] != null ||
        feesData?['variable_collect_per_item_fee'] != null ||
        feesData?['variable_collect_max_fee'] != null;
    if (!hasE && legacyCollectRate > 0) {
      return wholeDirham(counts.length * legacyCollectRate).toDouble();
    }
    var total = 0.0;
    for (final n in counts.values) {
      if (n < 1) continue;
      var fee = collectBase + (collectPerItem * n);
      if (collectMin > 0) fee = math.max(fee, collectMin);
      if (collectMax > 0) fee = math.min(fee, collectMax);
      total += math.max(0.0, fee);
    }
    return wholeDirham(total).toDouble();
  }

  final dashboardCollect = numberOfShops < 1 ? 0.0 : estimateCollect();

  // No address / no shops → estimate only (minimum dashboard fees).
  if (quoteAsync == null || numberOfShops < 1) {
    final snap = CheckoutFeeSnapshot(
      deliveryFee: numberOfShops < 1 ? 0.0 : dashboardDelivery,
      serviceFee: numberOfShops < 1 ? 0.0 : dashboardService,
      collectFee: numberOfShops < 1 ? 0.0 : dashboardCollect,
      isLoading: false,
      isExact: false,
      needsAddress: numberOfShops >= 1,
      baseDeliveryFee: baseFromConfig,
      perKmFee: perKmFromConfig,
      variableCollectFee: collectBase,
      feeSource: 'dashboard_estimate',
      deliveryHintKey: numberOfShops < 1
          ? 'price_breakdown.delivery_empty_cart'
          : 'price_breakdown.delivery_add_address',
    );
    return snap;
  }

  if (quoteAsync.isLoading) {
    // Hold last exact quote for same checkout to avoid 15→8 flash.
    if (previous != null && previous.isExact) {
      final snap = CheckoutFeeSnapshot(
        deliveryFee: previous.deliveryFee,
        serviceFee: previous.serviceFee,
        collectFee: previous.collectFee,
        isLoading: true,
        isExact: true,
        needsAddress: false,
        distanceKm: previous.distanceKm,
        baseDeliveryFee: previous.baseDeliveryFee,
        perKmFee: previous.perKmFee,
        variableCollectFee: previous.variableCollectFee,
        feeSource: previous.feeSource,
        deliveryHintKey: 'price_breakdown.delivery_updating',
        deliveryHintArgs: previous.deliveryHintArgs,
      );
      return snap;
    }
    final snap = CheckoutFeeSnapshot(
      deliveryFee: dashboardDelivery,
      serviceFee: dashboardService,
      collectFee: dashboardCollect,
      isLoading: true,
      isExact: false,
      needsAddress: false,
      baseDeliveryFee: baseFromConfig,
      perKmFee: perKmFromConfig,
      variableCollectFee: collectBase,
      feeSource: 'quote_loading',
      deliveryHintKey: 'price_breakdown.delivery_calculating',
    );
    return snap;
  }

  final result = quoteAsync.whenOrNull(data: (r) => r);
  if (result != null && result['success'] == true && result['data'] is Map) {
    final data = Map<String, dynamic>.from(result['data'] as Map);
    final delivery = wholeDirham(
      (data['delivery_fee'] as num?)?.toDouble() ?? dashboardDelivery,
    ).toDouble();
    final service = wholeDirham(
      (data['service_fee'] as num?)?.toDouble() ?? dashboardService,
    ).toDouble();
    final collect = wholeDirham(
      (data['collect_fee'] as num?)?.toDouble() ?? dashboardCollect,
    ).toDouble();
    final km = (data['distance_km'] as num?)?.toDouble();
    final base =
        (data['base_delivery_fee'] as num?)?.toDouble() ?? baseFromConfig;
    final perKm = (data['per_km_fee'] as num?)?.toDouble() ?? perKmFromConfig;
    final source = data['fee_source']?.toString() ?? 'distance';
    final distanceComponent =
        (data['distance_component'] as num?)?.toDouble() ?? 0.0;

    final usedZone = source == 'zone';
    final usedMinimum = !usedZone &&
        (source == 'dashboard_fallback' ||
            (base != null && distanceComponent + 0.001 < base));
    final distanceLabel = formatDeliveryDistance(km);

    final snap = CheckoutFeeSnapshot(
      deliveryFee: delivery,
      serviceFee: service,
      collectFee: collect,
      isLoading: false,
      isExact: true,
      needsAddress: false,
      distanceKm: km,
      baseDeliveryFee: base,
      perKmFee: perKm,
      variableCollectFee:
          (data['variable_collect_base_fee'] as num?)?.toDouble() ??
              (data['variable_collect_fee'] as num?)?.toDouble() ??
              collectBase,
      feeSource: source,
      deliveryHintKey: usedZone
          ? ''
          : (usedMinimum
              ? 'price_breakdown.delivery_minimum'
              : (distanceLabel.isEmpty
                  ? ''
                  : 'price_breakdown.delivery_by_distance')),
      deliveryHintArgs: usedZone || usedMinimum || distanceLabel.isEmpty
          ? null
          : {'distance': distanceLabel},
    );
    return snap;
  }

  // Quote failed → dashboard minimum.
  final snap = CheckoutFeeSnapshot(
    deliveryFee: dashboardDelivery,
    serviceFee: dashboardService,
    collectFee: dashboardCollect,
    isLoading: false,
    isExact: false,
    needsAddress: false,
    baseDeliveryFee: baseFromConfig,
    perKmFee: perKmFromConfig,
    variableCollectFee: collectBase,
    feeSource: 'dashboard_fallback',
    deliveryHintKey: '',
  );
  return snap;
}

/// Formats km for clients: meters under 1 km, otherwise km.
String formatDeliveryDistance(double? km) {
  if (km == null || km <= 0) return '';
  if (km < 1) {
    final meters = (km * 1000).round();
    return meters <= 0 ? '' : '$meters m';
  }
  final decimals = km >= 10 ? 1 : 2;
  return '${km.toStringAsFixed(decimals)} km';
}

/// Helper to get service fee with fallback to default
double getServiceFee(AsyncValue<Map<String, dynamic>> feesAsync) {
  return feesAsync.when(
    data: (result) {
      final data = _extractFeesData(result);
      if (data != null) {
        return wholeDirham((data['service_fee'] as num?)?.toDouble() ?? 1.0)
            .toDouble();
      }
      return 1.0;
    },
    loading: () => 1.0,
    error: (error, stack) => 1.0,
  );
}
