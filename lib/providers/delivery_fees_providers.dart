import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/repositories/delivery_fees_repository.dart';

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

  DeliveryFeeQuoteArgs({
    required this.latitude,
    required this.longitude,
    required List<int> businessOwnerIds,
  }) : businessOwnerIds = (businessOwnerIds.toSet().toList()..sort());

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
    return true;
  }

  @override
  int get hashCode => Object.hash(
        latitude,
        longitude,
        Object.hashAll(businessOwnerIds),
      );
}

/// Live quote from backend (same formula as order create).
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
  return double.parse((distanceOrBase + extra).toStringAsFixed(2));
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
    required this.isLoading,
    required this.isExact,
    required this.needsAddress,
    this.distanceKm,
    this.baseDeliveryFee,
    this.perKmFee,
    this.feeSource,
    this.deliveryHintKey = 'price_breakdown.delivery_estimate',
    this.deliveryHintArgs,
  });

  final double deliveryFee;
  final double serviceFee;
  final bool isLoading;
  final bool isExact;
  final bool needsAddress;
  final double? distanceKm;
  final double? baseDeliveryFee;
  final double? perKmFee;
  final String? feeSource;
  final String deliveryHintKey;
  final Map<String, String>? deliveryHintArgs;

  double totalWith(double subtotal) =>
      subtotal + deliveryFee + serviceFee;

  String get fingerprint =>
      '$deliveryFee|$serviceFee|$isLoading|$isExact|$needsAddress|$distanceKm|$feeSource';
}

String _lastCheckoutFeeLog = '';

CheckoutFeeSnapshot resolveCheckoutFees({
  required AsyncValue<Map<String, dynamic>> feesAsync,
  required AsyncValue<Map<String, dynamic>>? quoteAsync,
  required int numberOfShops,
  CheckoutFeeSnapshot? previous,
}) {
  final dashboardDelivery = getDeliveryFee(feesAsync, numberOfShops);
  final dashboardService = getServiceFee(feesAsync);
  final feesData = feesAsync.whenOrNull(data: _extractFeesData);
  final baseFromConfig =
      (feesData?['base_delivery_fee'] as num?)?.toDouble();
  final perKmFromConfig = (feesData?['per_km_fee'] as num?)?.toDouble();

  // No address / no shops → estimate only (minimum dashboard fees).
  if (quoteAsync == null || numberOfShops < 1) {
    final snap = CheckoutFeeSnapshot(
      deliveryFee: numberOfShops < 1 ? 0.0 : dashboardDelivery,
      serviceFee: numberOfShops < 1 ? 0.0 : dashboardService,
      isLoading: false,
      isExact: false,
      needsAddress: numberOfShops >= 1,
      baseDeliveryFee: baseFromConfig,
      perKmFee: perKmFromConfig,
      feeSource: 'dashboard_estimate',
      deliveryHintKey: numberOfShops < 1
          ? 'price_breakdown.delivery_empty_cart'
          : 'price_breakdown.delivery_add_address',
    );
    _logSnapshotOnce(snap);
    return snap;
  }

  if (quoteAsync.isLoading) {
    // Hold last exact quote for same checkout to avoid 15→8 flash.
    if (previous != null && previous.isExact) {
      final snap = CheckoutFeeSnapshot(
        deliveryFee: previous.deliveryFee,
        serviceFee: previous.serviceFee,
        isLoading: true,
        isExact: true,
        needsAddress: false,
        distanceKm: previous.distanceKm,
        baseDeliveryFee: previous.baseDeliveryFee,
        perKmFee: previous.perKmFee,
        feeSource: previous.feeSource,
        deliveryHintKey: 'price_breakdown.delivery_updating',
        deliveryHintArgs: previous.deliveryHintArgs,
      );
      _logSnapshotOnce(snap);
      return snap;
    }
    final snap = CheckoutFeeSnapshot(
      deliveryFee: dashboardDelivery,
      serviceFee: dashboardService,
      isLoading: true,
      isExact: false,
      needsAddress: false,
      baseDeliveryFee: baseFromConfig,
      perKmFee: perKmFromConfig,
      feeSource: 'quote_loading',
      deliveryHintKey: 'price_breakdown.delivery_calculating',
    );
    _logSnapshotOnce(snap);
    return snap;
  }

  final result = quoteAsync.whenOrNull(data: (r) => r);
  if (result != null && result['success'] == true && result['data'] is Map) {
    final data = Map<String, dynamic>.from(result['data'] as Map);
    final delivery = (data['delivery_fee'] as num?)?.toDouble() ?? dashboardDelivery;
    final service = (data['service_fee'] as num?)?.toDouble() ?? dashboardService;
    final km = (data['distance_km'] as num?)?.toDouble();
    final base = (data['base_delivery_fee'] as num?)?.toDouble() ?? baseFromConfig;
    final perKm = (data['per_km_fee'] as num?)?.toDouble() ?? perKmFromConfig;
    final source = data['fee_source']?.toString() ?? 'distance';
    final distanceComponent =
        (data['distance_component'] as num?)?.toDouble() ?? 0.0;

    final usedMinimum =
        source == 'dashboard_fallback' ||
        (base != null && distanceComponent + 0.001 < base);

    final snap = CheckoutFeeSnapshot(
      deliveryFee: delivery,
      serviceFee: service,
      isLoading: false,
      isExact: true,
      needsAddress: false,
      distanceKm: km,
      baseDeliveryFee: base,
      perKmFee: perKm,
      feeSource: source,
      // No "minimum fee" caption — only show distance when it raised the fee.
      deliveryHintKey: usedMinimum
          ? ''
          : 'price_breakdown.delivery_by_distance',
      deliveryHintArgs: usedMinimum
          ? null
          : {
              'km': (km ?? 0).toStringAsFixed(
                (km ?? 0) >= 10 ? 1 : 2,
              ),
            },
    );
    _logSnapshotOnce(snap);
    return snap;
  }

  // Quote failed → dashboard minimum (no caption).
  final snap = CheckoutFeeSnapshot(
    deliveryFee: dashboardDelivery,
    serviceFee: dashboardService,
    isLoading: false,
    isExact: false,
    needsAddress: false,
    baseDeliveryFee: baseFromConfig,
    perKmFee: perKmFromConfig,
    feeSource: 'dashboard_fallback',
    deliveryHintKey: '',
  );
  _logSnapshotOnce(snap);
  return snap;
}

void _logSnapshotOnce(CheckoutFeeSnapshot snap) {
  if (snap.fingerprint == _lastCheckoutFeeLog) return;
  _lastCheckoutFeeLog = snap.fingerprint;
  // ignore: avoid_print
  print(
    '[CheckoutFee] snapshot exact=${snap.isExact} loading=${snap.isLoading} '
    'needsAddress=${snap.needsAddress} delivery=${snap.deliveryFee} '
    'service=${snap.serviceFee} km=${snap.distanceKm} source=${snap.feeSource} '
    'hint=${snap.deliveryHintKey}',
  );
}

/// Helper to get service fee with fallback to default
double getServiceFee(AsyncValue<Map<String, dynamic>> feesAsync) {
  return feesAsync.when(
    data: (result) {
      final data = _extractFeesData(result);
      if (data != null) {
        return (data['service_fee'] ?? 1.0).toDouble();
      }
      return 1.0;
    },
    loading: () => 1.0,
    error: (error, stack) => 1.0,
  );
}
