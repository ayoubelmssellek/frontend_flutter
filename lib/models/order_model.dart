// models/order_model.dart
import 'package:flutter/foundation.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/utils/whole_dirham.dart';

enum OrderStatus { pending, accepted, delivered, cancelled }

class Order {
  final int id; // Database ID (from 'id' field)
  final int orderNumber; // Display order number (from 'order_id' field)
  final int? deliveryDriverId;
  final int clientId;
  final String clientName;
  final String clientPhone;
  final OrderStatus status;
  final double totalPrice;
  final String address;
  final String? locationName;
  final String? floor;
  final String? buildingName;
  final String? locationNotes;
  final bool isGift;
  final String? recipientName;
  final String? recipientPhone;
  final double? latitude; // ✅ GPS coordinates from customer's order
  final double? longitude; // ✅ GPS coordinates from customer's order
  final bool enableDriverTracking;
  final Map<String, OrderItem> items;
  final double subtotalPrice;
  final double discountAmount;
  final double deliveryFee;
  final double serviceFee;
  final double collectFee;
  final String? promoCode;
  final double promoDiscount;
  final String? promoScope;
  final String? promoStoreName;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? acceptedDate;
  final int itemCount;
  final String? notes; // ✅ NEW: Additional notes field

  const Order({
    required this.id,
    required this.orderNumber,
    this.deliveryDriverId,
    required this.clientId,
    required this.clientName,
    required this.clientPhone,
    required this.status,
    required this.totalPrice,
    required this.address,
    this.locationName,
    this.floor,
    this.buildingName,
    this.locationNotes,
    this.isGift = false,
    this.recipientName,
    this.recipientPhone,
    this.latitude,
    this.longitude,
    this.enableDriverTracking = false,
    required this.items,
    this.subtotalPrice = 0.0,
    this.discountAmount = 0.0,
    this.deliveryFee = 0.0,
    this.serviceFee = 0.0,
    this.collectFee = 0.0,
    this.promoCode,
    this.promoDiscount = 0.0,
    this.promoScope,
    this.promoStoreName,
    this.createdAt,
    this.updatedAt,
    this.acceptedDate,
    required this.itemCount,
    this.notes, // ✅ NEW: Optional notes
  });

  factory Order.fromFcmData({
    required int id,
    required int orderNumber,
    required int clientId,
    required double totalPrice,
    required String address,
    String? locationName,
    String? floor,
    String? buildingName,
    String? locationNotes,
    required Map<String, OrderItem> items,
    String? clientName,
    String? clientPhone,
    int? deliveryDriverId,
    double? latitude,
    double? longitude,
    bool enableDriverTracking = false,
    String? notes, // ✅ NEW: Optional notes parameter
  }) {
    return Order(
      id: id,
      orderNumber: orderNumber,
      clientId: clientId,
      clientName: clientName ?? 'Customer #$clientId',
      clientPhone: clientPhone ?? '',
      status: OrderStatus.pending,
      totalPrice: totalPrice,
      createdAt:
          DateTime.now(), // ADD THIS - sets current time for Firebase orders
      address: _parseString(address),
      locationName: _parseNullableString(locationName),
      floor: _parseNullableString(floor),
      buildingName: _parseNullableString(buildingName),
      locationNotes: _parseNullableString(locationNotes),
      latitude: latitude,
      longitude: longitude,
      enableDriverTracking: enableDriverTracking,
      items: items,
      subtotalPrice: 0.0,
      discountAmount: 0.0,
      deliveryFee: 0.0,
      serviceFee: 0.0,
      collectFee: 0.0,
      promoCode: null,
      itemCount: items.length,
      deliveryDriverId: deliveryDriverId,
      notes: _parseNullableString(notes), // ✅ NEW: Pass notes
    );
  }

  factory Order.empty() {
    return Order(
      id: 0,
      orderNumber: 0,
      clientId: 0,
      clientName: '',
      clientPhone: '',
      status: OrderStatus.pending,
      totalPrice: 0.0,
      address: '',
      locationName: null,
      floor: null,
      buildingName: null,
      locationNotes: null,
      latitude: null,
      longitude: null,
      enableDriverTracking: false,
      items: {},
      subtotalPrice: 0.0,
      discountAmount: 0.0,
      deliveryFee: 0.0,
      serviceFee: 0.0,
      collectFee: 0.0,
      promoCode: null,
      itemCount: 0,
      notes: null, // ✅ NEW: null for empty order
    );
  }

  factory Order.fromJson(Map<String, dynamic> json) {
    try {
      final pricing = json['pricing'] is Map<String, dynamic>
          ? json['pricing'] as Map<String, dynamic>
          : const <String, dynamic>{};
      final items = _parseOrderItems(json['items']);

      // ✅ Store both IDs
      final dbId = _parseInt(json['id']); // Database ID
      final displayOrderNumber = _parseInt(
        json['order_id'] ?? json['id'],
      ); // Display order number

      return Order(
        id: dbId, // Database ID for internal operations
        orderNumber: displayOrderNumber, // Display order number for UI
        deliveryDriverId: _parseNullableInt(
          json['delivery_driver_id'] ??
              json['delivery_man_id'] ??
              json['delivery_id'],
        ),
        clientId: _parseInt(json['client_id']),
        clientName: _parseString(json['client_name'] ?? json['Client_name']),
        clientPhone: _parseString(
          json['number_phone'] ?? json['client_phone'] ?? json['Client_phone'],
        ),
        status: _parseOrderStatus(json['status']),
        totalPrice: _parseDouble(pricing['total_price'] ?? json['total_price']),
        address: _parseString(json['address']),
        locationName: _parseNullableString(
          json['location_name'] ?? json['locationName'],
        ),
        floor: _parseNullableString(json['floor']),
        buildingName: _parseNullableString(
          json['building_name'] ?? json['buildingName'],
        ),
        locationNotes: _parseNullableString(
          json['location_notes'] ?? json['locationNotes'],
        ),
        isGift: _parseBool(json['is_gift'] ?? json['isGift']),
        recipientName: _parseNullableString(
          json['recipient_name'] ?? json['recipientName'],
        ),
        recipientPhone: _parseNullableString(
          json['recipient_phone'] ?? json['recipientPhone'],
        ),
        latitude: _parseNullableDouble(json['latitude'] ?? json['lat']),
        longitude: _parseNullableDouble(json['longitude'] ?? json['lng']),
        enableDriverTracking: _parseBool(json['enable_driver_tracking']),
        items: items,
        subtotalPrice: _parseDouble(
          pricing['subtotal_price'] ?? json['subtotal_price'],
        ),
        discountAmount: _parseDouble(
          pricing['discount_amount'] ?? json['discount_amount'],
        ),
        deliveryFee: _parseDouble(
          pricing['delivery_fee'] ?? json['delivery_fee'],
        ),
        serviceFee: _parseDouble(pricing['service_fee'] ?? json['service_fee']),
        collectFee: _parseDouble(
          pricing['collect_fee'] ?? json['collect_fee'] ?? 0,
        ),
        promoCode: _parseNullableString(
          pricing['promo_code'] ?? json['promo_code'],
        ),
        promoDiscount: _parseDouble(
          pricing['promo_discount'] ?? json['promo_discount'],
        ),
        promoScope: _parseNullableString(
          pricing['promo_scope'] ?? json['promo_scope'],
        ),
        promoStoreName: _parseNullableString(
          pricing['promo_store_name'] ?? json['promo_store_name'],
        ),
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'])
            : null,
        updatedAt: json['updated_at'] != null
            ? DateTime.parse(json['updated_at'])
            : null,
        acceptedDate: json['accepted_date'] != null
            ? DateTime.parse(json['accepted_date'])
            : null,
        itemCount: _parseInt(
          json['item_count'] ??
              items.values
                  .where((item) => item.sourceType != 'pack_item')
                  .length,
        ),
        notes: _parseString(json['notes']).trim().isNotEmpty
            ? _parseString(json['notes'])
            : null, // ✅ NEW: Parse notes
      );
    } catch (e) {
      rethrow;
    }
  }

  factory Order.fromApiJson(Map<String, dynamic> json) {
    try {
      final pricing = json['pricing'] is Map<String, dynamic>
          ? json['pricing'] as Map<String, dynamic>
          : const <String, dynamic>{};
      // ✅ Store both IDs
      final dbId = _parseInt(json['id']);
      final displayOrderNumber = _parseInt(json['order_id'] ?? json['id']);

      return Order(
        id: dbId, // Database ID
        orderNumber: displayOrderNumber, // Display order number
        deliveryDriverId: _parseNullableInt(
          json['delivery_driver_id'] ??
              json['delivery_man_id'] ??
              json['delivery_id'],
        ),
        clientId: _parseInt(json['client_id']),
        clientName: _parseString(json['client_name'] ?? json['Client_name']),
        clientPhone: _parseString(
          json['number_phone'] ?? json['client_phone'] ?? json['Client_phone'],
        ),
        status: _parseOrderStatus(json['status']),
        totalPrice: _parseDouble(pricing['total_price'] ?? json['total_price']),
        address: _parseString(json['address']),
        locationName: _parseNullableString(
          json['location_name'] ?? json['locationName'],
        ),
        floor: _parseNullableString(json['floor']),
        buildingName: _parseNullableString(
          json['building_name'] ?? json['buildingName'],
        ),
        locationNotes: _parseNullableString(
          json['location_notes'] ?? json['locationNotes'],
        ),
        isGift: _parseBool(json['is_gift'] ?? json['isGift']),
        recipientName: _parseNullableString(
          json['recipient_name'] ?? json['recipientName'],
        ),
        recipientPhone: _parseNullableString(
          json['recipient_phone'] ?? json['recipientPhone'],
        ),
        latitude: _parseNullableDouble(json['latitude'] ?? json['lat']),
        longitude: _parseNullableDouble(json['longitude'] ?? json['lng']),
        enableDriverTracking: _parseBool(json['enable_driver_tracking']),
        items: _parseOrderItems(json['items']),
        subtotalPrice: _parseDouble(
          pricing['subtotal_price'] ?? json['subtotal_price'],
        ),
        discountAmount: _parseDouble(
          pricing['discount_amount'] ?? json['discount_amount'],
        ),
        deliveryFee: _parseDouble(
          pricing['delivery_fee'] ?? json['delivery_fee'],
        ),
        serviceFee: _parseDouble(pricing['service_fee'] ?? json['service_fee']),
        collectFee: _parseDouble(
          pricing['collect_fee'] ?? json['collect_fee'] ?? 0,
        ),
        promoCode: _parseNullableString(
          pricing['promo_code'] ?? json['promo_code'],
        ),
        promoDiscount: _parseDouble(
          pricing['promo_discount'] ?? json['promo_discount'],
        ),
        promoScope: _parseNullableString(
          pricing['promo_scope'] ?? json['promo_scope'],
        ),
        promoStoreName: _parseNullableString(
          pricing['promo_store_name'] ?? json['promo_store_name'],
        ),
        createdAt: json['created_at'] != null
            ? DateTime.parse(json['created_at'])
            : null,
        updatedAt: json['updated_at'] != null
            ? DateTime.parse(json['updated_at'])
            : null,
        acceptedDate: json['accepted_date'] != null
            ? DateTime.parse(json['accepted_date'])
            : null,
        itemCount: _parseInt(
          json['item_count'] ??
              _parseOrderItems(
                json['items'],
              ).values.where((item) => item.sourceType != 'pack_item').length,
        ),
        notes: _parseString(json['notes']).trim().isNotEmpty
            ? _parseString(json['notes'])
            : null, // ✅ NEW: Parse notes
      );
    } catch (e) {
      rethrow;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'order_id': orderNumber,
      'delivery_driver_id': deliveryDriverId,
      'client_id': clientId,
      'client_name': clientName,
      'number_phone': clientPhone,
      'status': _orderStatusToString(status),
      'total_price': totalPrice.mad,
      'address': address,
      'location_name': locationName,
      'floor': floor,
      'building_name': buildingName,
      'location_notes': locationNotes,
      'latitude': latitude,
      'longitude': longitude,
      'enable_driver_tracking': enableDriverTracking,
      'items': items.map((key, item) => MapEntry(key, item.toJson())),
      'pricing': {
        'subtotal_price': subtotalPrice,
        'discount_amount': discountAmount,
        'delivery_fee': deliveryFee,
        'service_fee': serviceFee,
        'collect_fee': collectFee,
        'total_price': totalPrice,
        'promo_code': promoCode,
        'promo_discount': promoDiscount,
        'promo_scope': promoScope,
        'promo_store_name': promoStoreName,
      },
      'created_at': createdAt?.toIso8601String(),
      'updated_at': updatedAt?.toIso8601String(),
      'accepted_date': acceptedDate?.toIso8601String(),
      'item_count': itemCount,
      'notes': notes, // ✅ NEW: Include notes in JSON
    };
  }

  Order copyWith({
    int? id,
    int? orderNumber,
    int? deliveryDriverId,
    int? clientId,
    String? clientName,
    String? clientPhone,
    OrderStatus? status,
    double? totalPrice,
    String? address,
    String? locationName,
    String? floor,
    String? buildingName,
    String? locationNotes,
    double? latitude,
    double? longitude,
    bool? enableDriverTracking,
    Map<String, OrderItem>? items,
    double? subtotalPrice,
    double? discountAmount,
    double? deliveryFee,
    double? serviceFee,
    double? collectFee,
    String? promoCode,
    double? promoDiscount,
    String? promoScope,
    String? promoStoreName,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? acceptedDate,
    int? itemCount,
    String? notes, // ✅ NEW: Add notes parameter
  }) {
    return Order(
      id: id ?? this.id,
      orderNumber: orderNumber ?? this.orderNumber,
      deliveryDriverId: deliveryDriverId ?? this.deliveryDriverId,
      clientId: clientId ?? this.clientId,
      clientName: clientName ?? this.clientName,
      clientPhone: clientPhone ?? this.clientPhone,
      status: status ?? this.status,
      totalPrice: totalPrice ?? this.totalPrice,
      address: address ?? this.address,
      locationName: locationName ?? this.locationName,
      floor: floor ?? this.floor,
      buildingName: buildingName ?? this.buildingName,
      locationNotes: locationNotes ?? this.locationNotes,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      enableDriverTracking: enableDriverTracking ?? this.enableDriverTracking,
      items: items ?? this.items,
      subtotalPrice: subtotalPrice ?? this.subtotalPrice,
      discountAmount: discountAmount ?? this.discountAmount,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      serviceFee: serviceFee ?? this.serviceFee,
      collectFee: collectFee ?? this.collectFee,
      promoCode: promoCode ?? this.promoCode,
      promoDiscount: promoDiscount ?? this.promoDiscount,
      promoScope: promoScope ?? this.promoScope,
      promoStoreName: promoStoreName ?? this.promoStoreName,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      acceptedDate: acceptedDate ?? this.acceptedDate,
      itemCount: itemCount ?? this.itemCount,
      notes: notes ?? this.notes, // ✅ NEW: Copy notes
    );
  }

  bool get isAvailable => deliveryDriverId == null;
  bool get isAssignedToMe => deliveryDriverId != null;
  bool get canBeAccepted => status == OrderStatus.pending && isAvailable;

  String? get restaurantName {
    if (items.isEmpty) return null;
    return items.values.first.businessName;
  }

  String get customerName =>
      clientName.isNotEmpty ? clientName : 'Customer #$clientId';
  String get customerPhone => clientPhone.isNotEmpty ? clientPhone : 'Unknown';
  String? get restaurantAddress => 'Unknown';
  bool get isEmpty => id == 0;
  List<OrderItem> get itemsList => items.values.toList();

  // ✅ NEW: Check if order has notes
  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;

  // ✅ Check if order has GPS coordinates (sent from customer's device)
  bool get hasCoordinates => latitude != null && longitude != null;

  int get totalItemsQuantity {
    int total = 0;
    items.forEach((key, item) {
      total += item.quantity;
      item.extras?.forEach((extraKey, extra) {
        total += extra.quantity;
      });
    });
    return total;
  }

  int get topLevelItemCount =>
      items.values.where((item) => item.sourceType != 'pack_item').length;

  String get firstProductName {
    if (items.isEmpty) return 'No items';
    return items.values.first.productName;
  }

  String get itemsPreview {
    if (items.isEmpty) return 'No items';
    final itemNames = items.values
        .take(2)
        .map((item) => item.productName)
        .toList();
    final preview = itemNames.join(', ');

    if (items.length > 2) {
      return '$preview, +${items.length - 2} more';
    }

    return preview;
  }

  // ✅ Helper to get display ID with # prefix
  String get displayId => '#$orderNumber';

  @override
  String toString() {
    return 'Order(id: $id, orderNumber: #$orderNumber, status: $status, totalPrice: $totalPrice, client: $clientName, phone: $clientPhone, items: ${items.length}, itemCount: $itemCount, notes: ${notes?.substring(0, notes!.length > 20 ? 20 : notes!.length)}...)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Order && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  // ========== PRIVATE HELPER METHODS ==========

  static int _parseInt(dynamic value) {
    if (value == null) return 0;

    // If it's already an integer
    if (value is int) return value;

    // If it's a string, handle potential # prefix
    if (value is String) {
      // Remove # prefix if present
      final cleanValue = value.replaceFirst('#', '');
      return int.tryParse(cleanValue) ?? 0;
    }

    // If it's a double
    if (value is double) return value.toInt();

    return 0;
  }

  static int? _parseNullableInt(dynamic value) {
    if (value == null) return null;
    return _parseInt(value);
  }

  static double _parseDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? 0.0;
    return 0.0;
  }

  static String? _parseNullableString(dynamic value) {
    if (value == null) return null;
    final parsed = value.toString().trim();
    return parsed.isEmpty ? null : parsed;
  }

  static double? _parseNullableDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static String _parseString(dynamic value) {
    if (value == null) return '';
    return value.toString().trim();
  }

  static String _parseShopAvatar(dynamic value) {
    if (value == null) return '';
    if (value is String) return value.trim();
    if (value is List && value.isNotEmpty) {
      final first = value.first;
      return first == null ? '' : first.toString().trim();
    }
    return value.toString().trim();
  }

  static bool _parseBool(dynamic value) {
    if (value is bool) return value;
    if (value is int) return value == 1;
    if (value is String) {
      final v = value.toLowerCase().trim();
      return v == '1' || v == 'true' || v == 'yes';
    }
    return false;
  }

  static OrderStatus _parseOrderStatus(dynamic value) {
    final statusString = _parseString(value).toLowerCase();
    switch (statusString) {
      case 'pending':
        return OrderStatus.pending;
      case 'accepted':
        return OrderStatus.accepted;
      case 'delivered':
        return OrderStatus.delivered;
      case 'cancelled':
        return OrderStatus.cancelled;
      default:
        return OrderStatus.pending;
    }
  }

  static String _orderStatusToString(OrderStatus status) {
    switch (status) {
      case OrderStatus.pending:
        return 'pending';
      case OrderStatus.accepted:
        return 'accepted';
      case OrderStatus.delivered:
        return 'delivered';
      case OrderStatus.cancelled:
        return 'cancelled';
    }
  }

  // ✅ UPDATED: Parse items to handle both List and Map formats, including
  // nested pack payloads sent by delivery endpoints.
  static Map<String, OrderItem> _parseOrderItems(dynamic value) {
    if (value == null) {
      return {};
    }

    final items = <String, OrderItem>{};

    try {
      if (value is Map) {
        final itemsMap = value as Map<String, dynamic>;

        itemsMap.forEach((key, itemData) {
          try {
            if (itemData is Map<String, dynamic>) {
              final item = OrderItem.fromJson(itemData);
              items[key] = item;
            } else {}
          } catch (e) {}
        });
      } else if (value is List) {
        int flattenedIndex = 0;
        for (int i = 0; i < value.length; i++) {
          try {
            final itemData = value[i];
            if (itemData is Map<String, dynamic>) {
              // Pack entries contain nested `items`; flatten them for UI lists.
              if (itemData['source_type'] == 'pack' &&
                  itemData['items'] is List) {
                final packQuantity = _parseInt(itemData['quantity'] ?? 1);
                final packUnitPrice = _parseDouble(itemData['pack_price'] ?? 0);
                final packTotalPrice = _parseDouble(
                  itemData['pack_total_price'] ??
                      (packUnitPrice * (packQuantity > 0 ? packQuantity : 1)),
                );
                final normalizedPack = <String, dynamic>{
                  'order_item_id': itemData['pack_id'] ?? 0,
                  'pack_id': itemData['pack_id'],
                  'pack_name': itemData['pack_name'],
                  'source_type': 'pack',
                  'offer_target_type': itemData['offer_target_type'],
                  'offer_target_name': itemData['offer_target_name'],
                  'product_id': itemData['pack_id'] ?? 0,
                  'product_name': itemData['pack_name'] ?? 'Pack',
                  'product_image': itemData['pack_image'] ?? '',
                  'business_owner_id': itemData['business_owner_id'] ?? 0,
                  'business_name':
                      itemData['business_name'] ??
                      itemData['pack_name'] ??
                      'Pack',
                  'shop_avatar':
                      itemData['shop_avatar'] ??
                      itemData['business_logo'] ??
                      itemData['businessLogo'] ??
                      '',
                  'quantity': packQuantity > 0 ? packQuantity : 1,
                  'base_unit_price': packUnitPrice,
                  'final_unit_price': packUnitPrice,
                  'unit_price': packUnitPrice,
                  'price': packTotalPrice,
                  'total_price': packTotalPrice,
                };

                final packItem = OrderItem.fromJson(normalizedPack);
                items[flattenedIndex.toString()] = packItem;
                flattenedIndex++;

                final nestedItems = itemData['items'] as List;
                for (final nested in nestedItems) {
                  if (nested is! Map<String, dynamic>) {
                    continue;
                  }

                  final normalizedNested = <String, dynamic>{
                    ...nested,
                    'pack_id': nested['pack_id'] ?? itemData['pack_id'],
                    'pack_name': nested['pack_name'] ?? itemData['pack_name'],
                    'source_type': 'pack_item',
                    'business_owner_id':
                        nested['business_owner_id'] ??
                        itemData['business_owner_id'],
                    'business_name':
                        nested['business_name'] ??
                        itemData['business_name'] ??
                        itemData['pack_name'] ??
                        'Pack',
                    'shop_avatar':
                        nested['shop_avatar'] ??
                        itemData['shop_avatar'] ??
                        nested['business_logo'] ??
                        itemData['business_logo'] ??
                        '',
                  };

                  final item = OrderItem.fromJson(normalizedNested);
                  items[flattenedIndex.toString()] = item;
                  flattenedIndex++;
                }
                continue;
              }

              final item = OrderItem.fromJson(itemData);
              items[flattenedIndex.toString()] = item;
              flattenedIndex++;
            }
          } catch (e) {}
        }
      } else {}

      return items;
    } catch (e) {
      return {};
    }
  }
}

class OrderItem {
  final int orderItemId;
  final int? packId;
  final String? packName;
  final String sourceType;
  final String? offerTargetType;
  final String? offerTargetName;
  final int productId;
  final String productName;
  final String productImage;
  final int businessOwnerId;
  final String businessName;
  final String businessLogo;
  final double? businessLatitude;
  final double? businessLongitude;
  final int quantity;
  final double baseUnitPrice;
  final double finalUnitPrice;
  final double lineDiscountAmount;
  final double unitPrice;
  final double price;
  final Map<String, OrderExtra>? extras;
  final double totalPrice;
  final bool isVariablePrice;
  final String? unit;
  final double? budgetAmount;

  const OrderItem({
    required this.orderItemId,
    this.packId,
    this.packName,
    this.sourceType = 'product',
    this.offerTargetType,
    this.offerTargetName,
    required this.productId,
    required this.productName,
    required this.productImage,
    required this.businessOwnerId,
    required this.businessName,
    this.businessLogo = '',
    this.businessLatitude,
    this.businessLongitude,
    required this.quantity,
    this.baseUnitPrice = 0.0,
    this.finalUnitPrice = 0.0,
    this.lineDiscountAmount = 0.0,
    required this.unitPrice,
    required this.price,
    this.extras,
    required this.totalPrice,
    this.isVariablePrice = false,
    this.unit,
    this.budgetAmount,
  });

  bool get hasBusinessCoordinates =>
      businessLatitude != null && businessLongitude != null;

  String get quantityLabel => formatOrderQty(
        quantity,
        isVariablePrice: isVariablePrice,
        unit: unit,
        budgetAmount: resolvedBudgetAmount,
      );

  String get budgetHint => formatOrderBudgetHint(
        isVariablePrice: isVariablePrice,
        budgetAmount: resolvedBudgetAmount,
      );

  double? get resolvedBudgetAmount {
    if (!isVariablePrice) return null;
    if (budgetAmount != null && budgetAmount! > 0) return budgetAmount;
    if (unitPrice > 0) return unitPrice;
    if (finalUnitPrice > 0) return finalUnitPrice;
    if (totalPrice > 0) return totalPrice;
    if (price > 0) return price;
    return null;
  }

  factory OrderItem.empty() {
    return const OrderItem(
      orderItemId: 0,
      packId: null,
      packName: null,
      sourceType: 'product',
      offerTargetType: null,
      offerTargetName: null,
      productId: 0,
      productName: '',
      productImage: '',
      businessOwnerId: 0,
      businessName: '',
      businessLogo: '',
      businessLatitude: null,
      businessLongitude: null,
      quantity: 0,
      baseUnitPrice: 0.0,
      finalUnitPrice: 0.0,
      lineDiscountAmount: 0.0,
      unitPrice: 0.0,
      price: 0.0,
      extras: null,
      totalPrice: 0.0,
      isVariablePrice: false,
      unit: null,
      budgetAmount: null,
    );
  }

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    try {
      // Parse extras as Map if they exist
      Map<String, OrderExtra>? extras;
      if (json['extras'] != null) {
        if (json['extras'] is Map) {
          final extrasMap = json['extras'] as Map<String, dynamic>;
          if (extrasMap.isNotEmpty) {
            extras = {};
            extrasMap.forEach((key, value) {
              try {
                if (value is Map<String, dynamic>) {
                  extras![key] = OrderExtra.fromJson(value);
                }
              } catch (e) {}
            });
          }
        } else if (json['extras'] is List) {
          final extrasList = json['extras'] as List;
          if (extrasList.isNotEmpty) {
            extras = {};
            for (int i = 0; i < extrasList.length; i++) {
              final value = extrasList[i];
              if (value is Map<String, dynamic>) {
                try {
                  extras![i.toString()] = OrderExtra.fromJson(value);
                } catch (e) {}
              }
            }
          }
        }
      }

      final unitPrice = Order._parseDouble(
        json['final_unit_price'] ?? json['unit_price'] ?? json['price'] ?? 0.0,
      );

      final quantity = Order._parseInt(json['quantity'] ?? 1);

      final item = OrderItem(
        orderItemId: Order._parseInt(json['order_item_id'] ?? 0),
        packId: Order._parseNullableInt(json['pack_id']),
        packName: Order._parseNullableString(json['pack_name']),
        sourceType: (json['source_type']?.toString().trim().isNotEmpty ?? false)
            ? json['source_type'].toString().trim()
            : 'product',
        offerTargetType: Order._parseNullableString(json['offer_target_type']),
        offerTargetName: Order._parseNullableString(json['offer_target_name']),
        productId: Order._parseInt(json['product_id'] ?? 0),
        productName: json['product_name']?.toString() ?? 'Unknown Product',
        productImage: json['product_image']?.toString() ?? '',
        businessOwnerId: Order._parseInt(json['business_owner_id'] ?? 0),
        businessName: json['business_name']?.toString() ?? 'Unknown Store',
        businessLogo: Order._parseShopAvatar(json['shop_avatar']),
        businessLatitude: Order._parseNullableDouble(
          json['business_latitude'] ?? json['business_lat'] ?? json['latitude'],
        ),
        businessLongitude: Order._parseNullableDouble(
          json['business_longitude'] ??
              json['business_lng'] ??
              json['longitude'],
        ),
        quantity: quantity,
        baseUnitPrice: Order._parseDouble(
          json['base_unit_price'] ??
              json['final_unit_price'] ??
              json['unit_price'] ??
              json['price'] ??
              0.0,
        ),
        finalUnitPrice: Order._parseDouble(
          json['final_unit_price'] ??
              json['unit_price'] ??
              json['price'] ??
              0.0,
        ),
        lineDiscountAmount: Order._parseDouble(
          json['line_discount_amount'] ?? 0.0,
        ),
        unitPrice: unitPrice,
        price: Order._parseDouble(
          json['price'] ??
              json['line_total'] ??
              json['total_price'] ??
              (unitPrice * quantity),
        ),
        extras: extras,
        totalPrice: Order._parseDouble(
          json['total_price'] ??
              json['line_total'] ??
              json['price'] ??
              (unitPrice * quantity),
        ),
        isVariablePrice: Order._parseBool(json['is_variable_price']) ||
            ((json.containsKey('budget_amount') &&
                    Order._parseDouble(json['budget_amount']) > 0)),
        unit: Order._parseNullableString(json['unit']),
        budgetAmount: (() {
          if (json.containsKey('budget_amount')) {
            final raw = Order._parseDouble(json['budget_amount']);
            return raw > 0 ? raw : null;
          }
          // Only fall back to unit price when flagged variable.
          if (!Order._parseBool(json['is_variable_price'])) return null;
          final raw = Order._parseDouble(
            json['final_unit_price'] ?? json['unit_price'],
          );
          return raw > 0 ? raw : null;
        })(),
      );

      return item;
    } catch (e) {
      rethrow;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'order_item_id': orderItemId,
      'pack_id': packId,
      'pack_name': packName,
      'source_type': sourceType,
      'offer_target_type': offerTargetType,
      'offer_target_name': offerTargetName,
      'product_id': productId,
      'product_name': productName,
      'product_image': productImage,
      'business_owner_id': businessOwnerId,
      'business_name': businessName,
      'business_logo': businessLogo,
      'business_latitude': businessLatitude,
      'business_longitude': businessLongitude,
      'quantity': quantity,
      'base_unit_price': baseUnitPrice.mad,
      'final_unit_price': finalUnitPrice.mad,
      'line_discount_amount': lineDiscountAmount.mad,
      'unit_price': unitPrice.mad,
      'price': price.mad,
      'is_variable_price': isVariablePrice,
      'unit': unit,
      if (budgetAmount != null) 'budget_amount': budgetAmount,
      'extras': extras?.map((key, value) => MapEntry(key, value.toJson())),
      'total_price': totalPrice.mad,
    };
  }

  double get total => quantity * price;
  bool get isEmpty => productName.isEmpty && quantity == 0;
  List<OrderExtra> get extrasList => extras?.values.toList() ?? [];
  bool get isPackItem =>
      sourceType == 'pack' ||
      sourceType == 'pack_item' ||
      packId != null ||
      (packName?.trim().isNotEmpty ?? false);
  String get packDisplayName {
    if (packName?.trim().isNotEmpty ?? false) {
      return packName!.trim();
    }
    if (packId != null) {
      return 'Pack #$packId';
    }
    return 'Pack';
  }

  String get packGroupKey {
    if (packId != null) {
      return 'pack:$packId';
    }
    if (packName?.trim().isNotEmpty ?? false) {
      return 'pack-name:${packName!.trim().toLowerCase()}';
    }
    return 'pack-unknown';
  }

  double get subtotal {
    double total = price;
    extras?.forEach((key, extra) {
      total += extra.price;
    });
    return total;
  }

  @override
  String toString() {
    return 'OrderItem(productName: $productName, quantity: $quantity, unitPrice: $unitPrice, price: $price, totalPrice: $totalPrice, extras: ${extras?.length ?? 0})';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OrderItem &&
        other.productName == productName &&
        other.quantity == quantity &&
        other.price == price;
  }

  @override
  int get hashCode => Object.hash(productName, quantity, price);
}

class OrderExtra {
  final int orderItemId;
  final int productId;
  final String productName;
  final String productImage;
  final int quantity;
  final double baseUnitPrice;
  final double finalUnitPrice;
  final double lineDiscountAmount;
  final double unitPrice;
  final double price;

  const OrderExtra({
    required this.orderItemId,
    required this.productId,
    required this.productName,
    required this.productImage,
    required this.quantity,
    this.baseUnitPrice = 0.0,
    this.finalUnitPrice = 0.0,
    this.lineDiscountAmount = 0.0,
    required this.unitPrice,
    required this.price,
  });

  factory OrderExtra.fromJson(Map<String, dynamic> json) {
    try {
      return OrderExtra(
        orderItemId: Order._parseInt(json['order_item_id'] ?? 0),
        productId: Order._parseInt(json['product_id'] ?? 0),
        productName: json['product_name']?.toString() ?? 'Unknown Extra',
        productImage: json['product_image']?.toString() ?? '',
        quantity: Order._parseInt(json['quantity'] ?? 1),
        baseUnitPrice: Order._parseDouble(json['base_unit_price'] ?? 0.0),
        finalUnitPrice: Order._parseDouble(json['final_unit_price'] ?? 0.0),
        lineDiscountAmount: Order._parseDouble(
          json['line_discount_amount'] ?? 0.0,
        ),
        unitPrice: Order._parseDouble(
          json['final_unit_price'] ??
              json['unit_price'] ??
              json['price'] ??
              0.0,
        ),
        price: Order._parseDouble(
          json['total_price'] ?? json['line_total'] ?? json['price'] ?? 0.0,
        ),
      );
    } catch (e) {
      rethrow;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'order_item_id': orderItemId,
      'product_id': productId,
      'product_name': productName,
      'product_image': productImage,
      'quantity': quantity,
      'base_unit_price': baseUnitPrice.mad,
      'final_unit_price': finalUnitPrice.mad,
      'line_discount_amount': lineDiscountAmount.mad,
      'unit_price': unitPrice.mad,
      'price': price.mad,
    };
  }

  double get subtotal => price;

  @override
  String toString() {
    return 'OrderExtra(productName: $productName, quantity: $quantity, price: $price)';
  }
}
