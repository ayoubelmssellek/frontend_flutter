class DeliveryDriverIdResolver {
  DeliveryDriverIdResolver._();

  static int? fromUserData(Map<String, dynamic>? userDataMap) {
    if (userDataMap == null) return null;

    final directDriverId = _parseInt(userDataMap['delivery_driver_id']);
    if (directDriverId != null) return directDriverId;

    final deliveryDriver = userDataMap['delivery_driver'];
    if (deliveryDriver is Map) {
      final nestedDriverId = _parseInt(deliveryDriver['id']);
      if (nestedDriverId != null) return nestedDriverId;

      final nestedDeliveryDriverId = _parseInt(
        deliveryDriver['delivery_driver_id'],
      );
      if (nestedDeliveryDriverId != null) return nestedDeliveryDriverId;
    }

    return null;
  }

  static int? _parseInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    return int.tryParse(value.toString());
  }
}
