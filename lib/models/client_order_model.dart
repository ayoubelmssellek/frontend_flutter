import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/utils/whole_dirham.dart';

String _parseShopAvatar(dynamic value) {
  if (value == null) return '';
  if (value is String) return value.trim();
  if (value is List && value.isNotEmpty) {
    final first = value.first;
    return first == null ? '' : first.toString().trim();
  }
  return value.toString().trim();
}

@immutable
class ClientOrder {
  final int id; // Database ID (used for API calls like cancel)
  final int displayOrderId; // Display order number shown to user
  final int clientId;
  final DeliveryDriver? deliveryDriver;
  final OrderStatus status;
  final DateTime? acceptedDate;
  final double totalPrice;
  final String address;
  final String? locationName;
  final String? floor;
  final String? buildingName;
  final String? locationNotes;
  final bool isGift;
  final String? recipientName;
  final String? recipientPhone;
  final double? latitude;
  final double? longitude;
  final bool enableDriverTracking;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Map<String, ClientOrderItem> items;
  final double subtotalPrice;
  final double discountAmount;
  final double deliveryFee;
  final double serviceFee;
  final double collectFee;
  final String? promoCode;
  final double promoDiscount;
  final String? promoScope;
  final String? promoStoreName;
  final String? restaurantName;
  final List<String> storeNames;
  final int itemCount;
  final String? notes; // ✅ ADDED: Additional notes field

  const ClientOrder({
    required this.id,
    required this.displayOrderId,
    required this.clientId,
    required this.deliveryDriver,
    required this.status,
    required this.acceptedDate,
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
    required this.createdAt,
    required this.updatedAt,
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
    this.restaurantName,
    this.storeNames = const [],
    required this.itemCount,
    this.notes, // ✅ ADDED: Optional notes parameter
  });

  // Empty order for error handling
  factory ClientOrder.empty() {
    return ClientOrder(
      id: 0,
      displayOrderId: 0,
      clientId: 0,
      deliveryDriver: null,
      status: OrderStatus.pending,
      acceptedDate: null,
      totalPrice: 0.0,
      address: '',
      locationName: null,
      floor: null,
      buildingName: null,
      locationNotes: null,
      latitude: null,
      longitude: null,
      enableDriverTracking: false,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      items: {},
      subtotalPrice: 0.0,
      discountAmount: 0.0,
      deliveryFee: 0.0,
      serviceFee: 0.0,
      collectFee: 0.0,
      promoCode: null,
      restaurantName: null,
      storeNames: const [],
      itemCount: 0,
      notes: null, // ✅ ADDED: null for empty order
    );
  }

  bool get isEmpty => id == 0;

  // ✅ ADDED: Check if order has notes
  bool get hasNotes => notes != null && notes!.trim().isNotEmpty;

  factory ClientOrder.fromJson(Map<String, dynamic> json) {
    try {
      // Parse Database ID (id field - used for API calls)
      int databaseId = 0;
      final idValue = json['id'];
      if (idValue is int) {
        databaseId = idValue;
      } else if (idValue is String) {
        databaseId = int.tryParse(idValue) ?? 0;
      }

      // Parse Display Order ID (order_id field - shown to user)
      int displayOrderId = 0;
      final orderIdValue = json['order_id'];
      if (orderIdValue is int) {
        displayOrderId = orderIdValue;
      } else if (orderIdValue is String) {
        final cleanId = orderIdValue.replaceFirst('#', '');
        displayOrderId = int.tryParse(cleanId) ?? 0;
      }

      // Parse delivery driver
      DeliveryDriver? deliveryDriver;
      if (json['delivery_driver'] != null && json['delivery_driver'] is Map) {
        deliveryDriver = DeliveryDriver.fromJson(
          Map<String, dynamic>.from(json['delivery_driver'] as Map),
        );
      }

      // Parse items - FIXED: Handle List format from API
      Map<String, ClientOrderItem> items = {};
      String? restaurantName;

      if (json['items'] != null && json['items'] is List) {
        final itemsList = json['items'] as List<dynamic>;
        for (int i = 0; i < itemsList.length; i++) {
          try {
            final itemData = itemsList[i] as Map<String, dynamic>;
            final sourceType = itemData['source_type']?.toString();

            // Flatten pack groups into a parent pack row + child rows.
            if (sourceType == 'pack' && itemData['items'] is List) {
              final packId = int.tryParse(
                (itemData['pack_id'] ?? '').toString(),
              );
              final packName = itemData['pack_name']?.toString() ?? 'Pack';
              final packItems = itemData['items'] as List<dynamic>;
              final packQuantity =
                  int.tryParse(
                    (itemData['quantity'] ?? itemData['pack_quantity'] ?? 1)
                        .toString(),
                  ) ??
                  1;

              final packPrice =
                  double.tryParse(
                    (itemData['pack_price'] ?? itemData['price'])?.toString() ??
                        '',
                  ) ??
                  0.0;
              final packTotalPrice =
                  double.tryParse(
                    (itemData['pack_total_price'] ?? '').toString(),
                  ) ??
                  (packPrice * packQuantity);

              final parentKey = 'pack_parent_${packId ?? i}';
              items[parentKey] = ClientOrderItem(
                orderItemId: 0,
                productId: 0,
                productName: packName,
                productImage: itemData['pack_image']?.toString() ?? '',
                businessOwnerId:
                    int.tryParse(
                      (itemData['business_owner_id'] ?? '').toString(),
                    ) ??
                    0,
                businessName: itemData['business_name']?.toString() ?? 'N/A',
                businessLogo: _parseShopAvatar(itemData['shop_avatar']),
                quantity: packQuantity,
                baseUnitPrice: packPrice,
                finalUnitPrice: packPrice,
                lineDiscountAmount: 0,
                unitPrice: packPrice,
                price: packTotalPrice,
                sourceType: 'pack',
                packId: packId,
                packName: packName,
              );

              for (int j = 0; j < packItems.length; j++) {
                final child = packItems[j];
                if (child is! Map<String, dynamic>) continue;
                // Use pack_item_quantity (per-pack count) only when explicitly
                // provided. If absent, keep the quantity fromJson already parsed
                // from child['quantity'] (which IS the per-item-per-pack count).
                final perPackQty = child.containsKey('pack_item_quantity')
                    ? int.tryParse((child['pack_item_quantity']).toString())
                    : null;
                final childItem = ClientOrderItem.fromJson(child).copyWith(
                  businessOwnerId:
                      int.tryParse(
                        (child['business_owner_id'] ??
                                itemData['business_owner_id'] ??
                                '')
                            .toString(),
                      ) ??
                      0,
                  businessName:
                      (child['business_name']?.toString().trim().isNotEmpty ??
                          false)
                      ? child['business_name'].toString().trim()
                      : (itemData['business_name']?.toString().trim() ?? ''),
                  businessLogo: (() {
                    final childAvatar = _parseShopAvatar(
                      child['shop_avatar'] ??
                          child['business_logo'] ??
                          child['businessLogo'],
                    );
                    if (childAvatar.isNotEmpty) return childAvatar;
                    return _parseShopAvatar(
                      itemData['shop_avatar'] ??
                          itemData['business_logo'] ??
                          itemData['businessLogo'],
                    );
                  })(),
                  quantity: perPackQty, // null → keeps fromJson quantity
                  sourceType: 'pack_item',
                  packId: packId,
                  packName: packName,
                );
                items['pack_child_${packId ?? i}_$j'] = childItem;
              }

              if (restaurantName == null &&
                  (itemData['business_name']?.toString().isNotEmpty ?? false)) {
                restaurantName = itemData['business_name']?.toString();
              }
              continue;
            }

            final item = ClientOrderItem.fromJson(itemData);
            items[i.toString()] = item; // Use index as key

            // Get restaurant name from first item
            if (restaurantName == null && item.businessName.isNotEmpty) {
              restaurantName = item.businessName;
            }
          } catch (e) {}
        }
      } else if (json['items'] != null && json['items'] is Map) {
        // Fallback for Map format
        final itemsMap = json['items'] as Map<String, dynamic>;
        itemsMap.forEach((key, value) {
          try {
            if (value is Map<String, dynamic>) {
              final item = ClientOrderItem.fromJson(value);
              items[key] = item;

              if (restaurantName == null && item.businessName.isNotEmpty) {
                restaurantName = item.businessName;
              }
            }
          } catch (e) {}
        });
      } else {}

      // Parse dates
      DateTime createdAt = _parseDateTime(json['created_at']) ?? DateTime.now();
      DateTime updatedAt = _parseDateTime(json['updated_at']) ?? createdAt;
      final pricing = json['pricing'] is Map<String, dynamic>
          ? json['pricing'] as Map<String, dynamic>
          : const <String, dynamic>{};

      // ✅ ADDED: Parse notes from JSON
      final String? notes = _parseNotes(json['notes']);

      final storeNames = <String>[];
      final rawStoreNames = json['store_names'];
      if (rawStoreNames is List) {
        for (final raw in rawStoreNames) {
          final name = raw?.toString().trim() ?? '';
          if (name.isEmpty) continue;
          final lower = name.toLowerCase();
          if (lower == 'unknown store' ||
              lower == 'unknown' ||
              lower == 'n/a') {
            continue;
          }
          if (!storeNames.contains(name)) {
            storeNames.add(name);
          }
        }
      }

      final resolvedRestaurantName =
          restaurantName ??
          (storeNames.isNotEmpty ? storeNames.first : null);

      final order = ClientOrder(
        id: databaseId, // Database ID for API calls
        displayOrderId: displayOrderId, // Display order number for UI
        clientId: _parseInt(json['client_id']),
        deliveryDriver: deliveryDriver,
        status: _parseOrderStatus((json['status'] ?? '').toString()),
        acceptedDate: _parseDateTime(json['accepted_date']),
        totalPrice:
            double.tryParse(
              (pricing['total_price'] ?? json['total_price'])?.toString() ??
                  '0',
            ) ??
            0.0,
        address: _parseNullableString(json['address']) ?? '',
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
        createdAt: createdAt,
        updatedAt: updatedAt,
        items: items,
        subtotalPrice:
            double.tryParse(
              (pricing['subtotal_price'] ?? json['subtotal_price'])
                      ?.toString() ??
                  '0',
            ) ??
            0.0,
        discountAmount:
            double.tryParse(
              (pricing['discount_amount'] ?? json['discount_amount'])
                      ?.toString() ??
                  '0',
            ) ??
            0.0,
        deliveryFee:
            double.tryParse(
              (pricing['delivery_fee'] ?? json['delivery_fee'])?.toString() ??
                  '0',
            ) ??
            0.0,
        serviceFee:
            double.tryParse(
              (pricing['service_fee'] ?? json['service_fee'])?.toString() ??
                  '0',
            ) ??
            0.0,
        collectFee:
            double.tryParse(
              (pricing['collect_fee'] ?? json['collect_fee'])?.toString() ??
                  '0',
            ) ??
            0.0,
        promoCode: (pricing['promo_code'] ?? json['promo_code'])?.toString(),
        promoDiscount:
            double.tryParse(
              (pricing['promo_discount'] ?? json['promo_discount'])
                      ?.toString() ??
                  '0',
            ) ??
            0.0,
        promoScope: _parseNullableString(
          pricing['promo_scope'] ?? json['promo_scope'],
        ),
        promoStoreName: _parseNullableString(
          pricing['promo_store_name'] ?? json['promo_store_name'],
        ),
        restaurantName: resolvedRestaurantName,
        storeNames: storeNames,
        itemCount: _parseInt(
          json['item_count'],
          fallback: items.values
              .where((item) => item.sourceType != 'pack_item')
              .length,
        ),
        notes: notes, // ✅ ADDED: Include notes
      );

      return order;
    } catch (e) {
      return ClientOrder.empty();
    }
  }

  static String? _parseNotes(dynamic notesValue) {
    if (notesValue == null) return null;
    final notesString = notesValue.toString().trim();
    return notesString.isNotEmpty ? notesString : null;
  }

  static String? _parseNullableString(dynamic value) {
    if (value == null) return null;
    final parsed = value.toString().trim();
    return parsed.isNotEmpty ? parsed : null;
  }

  static double? _parseNullableDouble(dynamic value) {
    if (value == null) return null;
    if (value is double) return value;
    if (value is int) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  static int _parseInt(dynamic value, {int fallback = 0}) {
    if (value == null) return fallback;
    if (value is int) return value;
    if (value is double) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? fallback;
    return fallback;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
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

  static OrderStatus _parseOrderStatus(String status) {
    switch (status.toLowerCase().trim()) {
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'client_id': clientId,
    'delivery_driver': deliveryDriver?.toJson(),
    'status': _statusToString(status),
    'accepted_date': acceptedDate?.toIso8601String(),
    'total_price': totalPrice.mad,
    'address': address,
    'location_name': locationName,
    'floor': floor,
    'building_name': buildingName,
    'location_notes': locationNotes,
    'latitude': latitude,
    'longitude': longitude,
    'enable_driver_tracking': enableDriverTracking,
    'created_at': createdAt.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
    'items': items.map((key, value) => MapEntry(key, value.toJson())),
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
    'item_count': itemCount,
    'store_names': storeNames,
    'restaurant_name': restaurantName,
    'notes': notes, // ✅ ADDED: Include notes in JSON
  };

  static String _statusToString(OrderStatus status) {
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

  // Helper getters for compatibility with existing code
  List<ClientOrderItem> get itemsList => items.values.toList();

  // Get total items quantity (sum of all item quantities including extras)
  int get totalItemsQuantity {
    int total = 0;
    items.forEach((key, item) {
      total += item.quantity;
      // Add extras quantities
      item.extras?.forEach((extraKey, extra) {
        total += extra.quantity;
      });
    });
    return total;
  }

  int get topLevelItemCount =>
      items.values.where((item) => item.sourceType != 'pack_item').length;

  // Get first product name for display
  String get firstProductName {
    if (items.isEmpty) return 'No items';
    return items.values.first.productName;
  }

  // Get items preview text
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

  // Check if order can be rated (delivered and has driver and not already rated)
  bool get canBeRated =>
      status == OrderStatus.delivered &&
      deliveryDriver != null &&
      !deliveryDriver!.isRated;

  // Get last delivered order
  static ClientOrder? getLastDeliveredOrder(List<ClientOrder> orders) {
    final deliveredOrders = orders
        .where((order) => order.status == OrderStatus.delivered)
        .toList();
    if (deliveredOrders.isEmpty) return null;

    deliveredOrders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return deliveredOrders.first;
  }

  ClientOrder copyWith({
    int? id,
    int? displayOrderId,
    int? clientId,
    DeliveryDriver? deliveryDriver,
    OrderStatus? status,
    DateTime? acceptedDate,
    double? totalPrice,
    String? address,
    String? locationName,
    String? floor,
    String? buildingName,
    String? locationNotes,
    double? latitude,
    double? longitude,
    bool? enableDriverTracking,
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, ClientOrderItem>? items,
    double? subtotalPrice,
    double? discountAmount,
    double? deliveryFee,
    double? serviceFee,
    double? collectFee,
    String? promoCode,
    double? promoDiscount,
    String? promoScope,
    String? promoStoreName,
    String? restaurantName,
    List<String>? storeNames,
    int? itemCount,
    String? notes, // ✅ ADDED: Add notes parameter
  }) {
    return ClientOrder(
      id: id ?? this.id,
      displayOrderId: displayOrderId ?? this.displayOrderId,
      clientId: clientId ?? this.clientId,
      deliveryDriver: deliveryDriver ?? this.deliveryDriver,
      status: status ?? this.status,
      acceptedDate: acceptedDate ?? this.acceptedDate,
      totalPrice: totalPrice ?? this.totalPrice,
      address: address ?? this.address,
      locationName: locationName ?? this.locationName,
      floor: floor ?? this.floor,
      buildingName: buildingName ?? this.buildingName,
      locationNotes: locationNotes ?? this.locationNotes,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      enableDriverTracking: enableDriverTracking ?? this.enableDriverTracking,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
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
      restaurantName: restaurantName ?? this.restaurantName,
      storeNames: storeNames ?? this.storeNames,
      itemCount: itemCount ?? this.itemCount,
      notes: notes ?? this.notes, // ✅ ADDED: Copy notes
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ClientOrder && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'ClientOrder(id: $id, status: $status, totalPrice: $totalPrice, hasNotes: $hasNotes)';
  }
}

@immutable
class ClientOrderItem {
  final int orderItemId;
  final int productId;
  final String productName;
  final String productImage;
  final int businessOwnerId;
  final String businessName;
  final String businessLogo;
  final int quantity;
  final double baseUnitPrice;
  final double finalUnitPrice;
  final double lineDiscountAmount;
  final double unitPrice;
  final double price;
  final Map<String, ClientOrderExtra>? extras;
  final String sourceType;
  final int? packId;
  final String? packName;
  final String? offerTargetType;
  final String? offerTargetName;
  final bool isVariablePrice;
  final String? unit;
  /// Prepaid shopping budget (MAD) when [isVariablePrice] — same as unit price.
  final double? budgetAmount;

  const ClientOrderItem({
    required this.orderItemId,
    required this.productId,
    required this.productName,
    required this.productImage,
    required this.businessOwnerId,
    required this.businessName,
    this.businessLogo = '',
    required this.quantity,
    this.baseUnitPrice = 0.0,
    this.finalUnitPrice = 0.0,
    this.lineDiscountAmount = 0.0,
    required this.unitPrice,
    required this.price,
    this.extras,
    this.sourceType = 'product',
    this.packId,
    this.packName,
    this.offerTargetType,
    this.offerTargetName,
    this.isVariablePrice = false,
    this.unit,
    this.budgetAmount,
  });

  bool get isPackItem => sourceType == 'pack' || sourceType == 'pack_item';
  bool get hasOfferTarget =>
      (offerTargetType?.trim().isNotEmpty ?? false) ||
      (offerTargetName?.trim().isNotEmpty ?? false);

  String get quantityLabel => formatOrderQty(
        quantity,
        isVariablePrice: isVariablePrice,
        unit: unit,
        budgetAmount: resolvedBudgetAmount,
      );

  /// Budget line hint (empty for fixed-price items).
  String get budgetHint => formatOrderBudgetHint(
        isVariablePrice: isVariablePrice,
        budgetAmount: resolvedBudgetAmount,
      );

  double? get resolvedBudgetAmount {
    if (!isVariablePrice) return null;
    if (budgetAmount != null && budgetAmount! > 0) return budgetAmount;
    if (unitPrice > 0) return unitPrice;
    if (finalUnitPrice > 0) return finalUnitPrice;
    if (price > 0) return price;
    return null;
  }

  String get packGroupKey {
    if (packId != null) return 'pack_$packId';
    if (packName != null && packName!.trim().isNotEmpty) {
      return 'pack_${packName!.trim().toLowerCase()}';
    }
    return 'pack_unknown';
  }

  String get packDisplayName {
    if (packName != null && packName!.trim().isNotEmpty) return packName!;
    return productName;
  }

  factory ClientOrderItem.fromJson(Map<String, dynamic> json) {
    try {
      // Parse extras if they exist - FIXED for API structure
      Map<String, ClientOrderExtra>? extras;
      if (json['extras'] != null && json['extras'] is Map) {
        final extrasMap = json['extras'] as Map<String, dynamic>;
        if (extrasMap.isNotEmpty) {
          extras = {};
          extrasMap.forEach((key, value) {
            try {
              if (value is Map<String, dynamic>) {
                extras![key] = ClientOrderExtra.fromJson(value);
              }
            } catch (e) {}
          });
        }
      } else if (json['extras'] != null && json['extras'] is List) {
        final extrasList = json['extras'] as List<dynamic>;
        if (extrasList.isNotEmpty) {
          extras = {};
          for (int i = 0; i < extrasList.length; i++) {
            final value = extrasList[i];
            if (value is Map<String, dynamic>) {
              extras![i.toString()] = ClientOrderExtra.fromJson(value);
            }
          }
        }
      }

      final sourceType =
          (json['source_type']?.toString().trim().isNotEmpty ?? false)
          ? json['source_type'].toString().trim()
          : 'product';

      final packId = int.tryParse((json['pack_id'] ?? '').toString());
      final packName =
          (json['pack_name']?.toString().trim().isNotEmpty ?? false)
          ? json['pack_name'].toString().trim()
          : null;

      final item = ClientOrderItem(
        orderItemId: ClientOrder._parseInt(json['order_item_id']),
        productId: ClientOrder._parseInt(json['product_id']),
        productName:
            ClientOrder._parseNullableString(json['product_name']) ??
            'Unknown Product',
        productImage:
            ClientOrder._parseNullableString(json['product_image']) ?? '',
        businessOwnerId: ClientOrder._parseInt(json['business_owner_id']),
        businessName:
            ClientOrder._parseNullableString(json['business_name']) ?? '',
        businessLogo: _parseShopAvatar(json['shop_avatar']),
        quantity: ClientOrder._parseInt(json['quantity'], fallback: 1),
        baseUnitPrice:
            double.tryParse(json['base_unit_price']?.toString() ?? '0') ?? 0.0,
        finalUnitPrice:
            double.tryParse(json['final_unit_price']?.toString() ?? '0') ?? 0.0,
        lineDiscountAmount:
            double.tryParse(json['line_discount_amount']?.toString() ?? '0') ??
            0.0,
        unitPrice:
            double.tryParse(
              (json['final_unit_price'] ?? json['unit_price'])?.toString() ??
                  '0',
            ) ??
            0.0,
        price:
            double.tryParse(
              (json['total_price'] ?? json['line_total'] ?? json['price'])
                      ?.toString() ??
                  '0',
            ) ??
            0.0,
        extras: extras,
        sourceType: sourceType,
        packId: packId,
        packName: packName,
        offerTargetType: ClientOrder._parseNullableString(
          json['offer_target_type'],
        ),
        offerTargetName: ClientOrder._parseNullableString(
          json['offer_target_name'],
        ),
        isVariablePrice: ClientOrder._parseBool(json['is_variable_price']) ||
            (json.containsKey('budget_amount') &&
                (double.tryParse(json['budget_amount']?.toString() ?? '') ??
                        0) >
                    0),
        unit: ClientOrder._parseNullableString(json['unit']),
        budgetAmount: (() {
          if (json.containsKey('budget_amount')) {
            final raw = double.tryParse(json['budget_amount']?.toString() ?? '');
            if (raw != null && raw > 0) return raw;
            return null;
          }
          if (!ClientOrder._parseBool(json['is_variable_price'])) return null;
          final raw = double.tryParse(
            (json['final_unit_price'] ?? json['unit_price'])?.toString() ?? '',
          );
          if (raw != null && raw > 0) return raw;
          return null;
        })(),
      );

      return item;
    } catch (e) {
      // Return a fallback item
      return const ClientOrderItem(
        orderItemId: 0,
        productId: 0,
        productName: 'Error Loading Item',
        productImage: '',
        businessOwnerId: 0,
        businessName: 'Unknown Store',
        businessLogo: '',
        quantity: 1,
        baseUnitPrice: 0.0,
        finalUnitPrice: 0.0,
        lineDiscountAmount: 0.0,
        unitPrice: 0.0,
        price: 0.0,
        extras: null,
        sourceType: 'product',
        offerTargetType: null,
        offerTargetName: null,
        isVariablePrice: false,
        unit: null,
        budgetAmount: null,
      );
    }
  }
  Map<String, dynamic> toJson() => {
    'order_item_id': orderItemId,
    'product_id': productId,
    'product_name': productName,
    'product_image': productImage,
    'business_owner_id': businessOwnerId,
    'business_name': businessName,
    'shop_avatar': businessLogo,
    'quantity': quantity,
    'base_unit_price': baseUnitPrice.mad,
    'final_unit_price': finalUnitPrice.mad,
    'line_discount_amount': lineDiscountAmount.mad,
    'unit_price': unitPrice.mad,
    'price': price.mad,
    'extras': extras?.map((key, value) => MapEntry(key, value.toJson())),
    'source_type': sourceType,
    'pack_id': packId,
    'pack_name': packName,
    'offer_target_type': offerTargetType,
    'offer_target_name': offerTargetName,
    'is_variable_price': isVariablePrice,
    'unit': unit,
    if (budgetAmount != null) 'budget_amount': budgetAmount,
  };

  // Calculate item subtotal including extras
  double get subtotal {
    double total = price; // Main item price already includes quantity
    // Add extras prices
    extras?.forEach((key, extra) {
      total += extra.price;
    });
    return total;
  }

  // Get all extras as list
  List<ClientOrderExtra> get extrasList => extras?.values.toList() ?? [];

  // Getter for compatibility with existing code
  Product get product =>
      Product(name: productName, image: productImage, price: unitPrice);

  ClientOrderItem copyWith({
    int? orderItemId,
    int? productId,
    String? productName,
    String? productImage,
    int? businessOwnerId,
    String? businessName,
    String? businessLogo,
    int? quantity,
    double? baseUnitPrice,
    double? finalUnitPrice,
    double? lineDiscountAmount,
    double? unitPrice,
    double? price,
    Map<String, ClientOrderExtra>? extras,
    String? sourceType,
    int? packId,
    String? packName,
    String? offerTargetType,
    String? offerTargetName,
    bool? isVariablePrice,
    String? unit,
  }) {
    return ClientOrderItem(
      orderItemId: orderItemId ?? this.orderItemId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      productImage: productImage ?? this.productImage,
      businessOwnerId: businessOwnerId ?? this.businessOwnerId,
      businessName: businessName ?? this.businessName,
      businessLogo: businessLogo ?? this.businessLogo,
      quantity: quantity ?? this.quantity,
      baseUnitPrice: baseUnitPrice ?? this.baseUnitPrice,
      finalUnitPrice: finalUnitPrice ?? this.finalUnitPrice,
      lineDiscountAmount: lineDiscountAmount ?? this.lineDiscountAmount,
      unitPrice: unitPrice ?? this.unitPrice,
      price: price ?? this.price,
      extras: extras ?? this.extras,
      sourceType: sourceType ?? this.sourceType,
      packId: packId ?? this.packId,
      packName: packName ?? this.packName,
      offerTargetType: offerTargetType ?? this.offerTargetType,
      offerTargetName: offerTargetName ?? this.offerTargetName,
      isVariablePrice: isVariablePrice ?? this.isVariablePrice,
      unit: unit ?? this.unit,
    );
  }
}

@immutable
class ClientOrderExtra {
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

  const ClientOrderExtra({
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

  factory ClientOrderExtra.fromJson(Map<String, dynamic> json) {
    return ClientOrderExtra(
      orderItemId: ClientOrder._parseInt(json['order_item_id']),
      productId: ClientOrder._parseInt(json['product_id']),
      productName:
          ClientOrder._parseNullableString(json['product_name']) ??
          'Unknown Extra',
      productImage:
          ClientOrder._parseNullableString(json['product_image']) ?? '',
      quantity: ClientOrder._parseInt(json['quantity']),
      baseUnitPrice:
          double.tryParse(json['base_unit_price']?.toString() ?? '0') ?? 0.0,
      finalUnitPrice:
          double.tryParse(json['final_unit_price']?.toString() ?? '0') ?? 0.0,
      lineDiscountAmount:
          double.tryParse(json['line_discount_amount']?.toString() ?? '0') ??
          0.0,
      unitPrice:
          double.tryParse(
            (json['final_unit_price'] ?? json['unit_price'])?.toString() ?? '0',
          ) ??
          0.0,
      price:
          double.tryParse(
            (json['total_price'] ?? json['line_total'] ?? json['price'])
                    ?.toString() ??
                '0',
          ) ??
          0.0,
    );
  }

  Map<String, dynamic> toJson() => {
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

  // Calculate extra subtotal
  double get subtotal => price; // Price already includes quantity

  ClientOrderExtra copyWith({
    int? orderItemId,
    int? productId,
    String? productName,
    String? productImage,
    int? quantity,
    double? baseUnitPrice,
    double? finalUnitPrice,
    double? lineDiscountAmount,
    double? unitPrice,
    double? price,
  }) {
    return ClientOrderExtra(
      orderItemId: orderItemId ?? this.orderItemId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      productImage: productImage ?? this.productImage,
      quantity: quantity ?? this.quantity,
      baseUnitPrice: baseUnitPrice ?? this.baseUnitPrice,
      finalUnitPrice: finalUnitPrice ?? this.finalUnitPrice,
      lineDiscountAmount: lineDiscountAmount ?? this.lineDiscountAmount,
      unitPrice: unitPrice ?? this.unitPrice,
      price: price ?? this.price,
    );
  }
}

// Simple Product class for compatibility
class Product {
  final String name;
  final String image;
  final double price;

  Product({required this.name, required this.image, required this.price});
}

@immutable
class DeliveryDriver {
  final int id;
  final String name;
  final String? phone;
  final bool isActive;
  final String? avatar;
  final bool isRated;

  const DeliveryDriver({
    required this.id,
    required this.name,
    this.phone,
    required this.isActive,
    required this.avatar,
    this.isRated = false,
  });

  factory DeliveryDriver.fromJson(Map<String, dynamic> json) {
    final rawActive = json['is_active'];
    final bool isActive = rawActive is bool
        ? rawActive
        : rawActive is int
        ? rawActive == 1
        : rawActive is String
        ? rawActive == '1' || rawActive.toLowerCase() == 'true'
        : false;

    return DeliveryDriver(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      name: json['name']?.toString() ?? 'N/A',
      phone: json['phone']?.toString() ?? json['number_phone']?.toString(),
      isActive: isActive,
      avatar: ClientOrder._parseNullableString(json['avatar']),
      isRated: ClientOrder._parseBool(json['is_rated']),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'phone': phone,
    'is_active': isActive ? 1 : 0,
    'avatar': avatar,
    'is_rated': isRated,
  };

  DeliveryDriver copyWith({
    int? id,
    String? name,
    String? phone,
    bool? isActive,
    String? avatar,
    bool? isRated,
  }) {
    return DeliveryDriver(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      isActive: isActive ?? this.isActive,
      avatar: avatar ?? this.avatar,
      isRated: isRated ?? this.isRated,
    );
  }
}

enum OrderStatus { pending, accepted, delivered, cancelled }
