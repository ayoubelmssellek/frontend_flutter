import 'package:flutter/foundation.dart';
import 'dart:convert';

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
  final double? latitude;
  final double? longitude;
  final bool enableDriverTracking;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Map<String, ClientOrderItem> items;
  final String? restaurantName;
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
    this.latitude,
    this.longitude,
    this.enableDriverTracking = false,
    required this.createdAt,
    required this.updatedAt,
    required this.items,
    this.restaurantName,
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
      restaurantName: null,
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
        deliveryDriver = DeliveryDriver.fromJson(json['delivery_driver']);
      }

      // Parse items - FIXED: Handle List format from API
      Map<String, ClientOrderItem> items = {};
      String? restaurantName;

      if (json['items'] != null && json['items'] is List) {
        final itemsList = json['items'] as List<dynamic>;
        for (int i = 0; i < itemsList.length; i++) {
          try {
            final itemData = itemsList[i] as Map<String, dynamic>;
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
      DateTime createdAt = DateTime.parse(json['created_at'] as String);
      DateTime updatedAt = json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : createdAt;

      // ✅ ADDED: Parse notes from JSON
      final String? notes = _parseNotes(json['notes']);

      final order = ClientOrder(
        id: databaseId, // Database ID for API calls
        displayOrderId: displayOrderId, // Display order number for UI
        clientId: json['client_id'] as int? ?? 0,
        deliveryDriver: deliveryDriver,
        status: _parseOrderStatus(json['status'] as String),
        acceptedDate: json['accepted_date'] != null
            ? DateTime.parse(json['accepted_date'] as String)
            : null,
        totalPrice:
            double.tryParse(json['total_price']?.toString() ?? '0') ?? 0.0,
        address: json['address'] as String? ?? '',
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
        latitude: _parseNullableDouble(json['latitude'] ?? json['lat']),
        longitude: _parseNullableDouble(json['longitude'] ?? json['lng']),
        enableDriverTracking: _parseBool(json['enable_driver_tracking']),
        createdAt: createdAt,
        updatedAt: updatedAt,
        items: items,
        restaurantName: restaurantName,
        itemCount: json['item_count'] as int? ?? items.length,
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
    switch (status) {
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
    'total_price': totalPrice.toStringAsFixed(2),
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
    'item_count': itemCount,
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
    String? restaurantName,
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
      restaurantName: restaurantName ?? this.restaurantName,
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
  final int quantity;
  final double unitPrice;
  final double price;
  final Map<String, ClientOrderExtra>? extras;

  const ClientOrderItem({
    required this.orderItemId,
    required this.productId,
    required this.productName,
    required this.productImage,
    required this.businessOwnerId,
    required this.businessName,
    required this.quantity,
    required this.unitPrice,
    required this.price,
    this.extras,
  });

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
      }

      final item = ClientOrderItem(
        orderItemId: json['order_item_id'] as int? ?? 0,
        productId: json['product_id'] as int? ?? 0,
        productName: json['product_name'] as String? ?? 'Unknown Product',
        productImage: json['product_image'] as String? ?? '',
        businessOwnerId: json['business_owner_id'] as int? ?? 0,
        businessName: json['business_name'] as String? ?? 'Unknown Store',
        quantity: json['quantity'] as int? ?? 1, // Default to 1 if not provided
        unitPrice:
            double.tryParse(json['unit_price']?.toString() ?? '0') ?? 0.0,
        price: double.tryParse(json['price']?.toString() ?? '0') ?? 0.0,
        extras: extras,
      );

      return item;
    } catch (e) {
      // Return a fallback item
      return ClientOrderItem(
        orderItemId: 0,
        productId: 0,
        productName: 'Error Loading Item',
        productImage: '',
        businessOwnerId: 0,
        businessName: 'Unknown Store',
        quantity: 1,
        unitPrice: 0.0,
        price: 0.0,
        extras: null,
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
    'quantity': quantity,
    'unit_price': unitPrice.toStringAsFixed(2),
    'price': price.toStringAsFixed(2),
    'extras': extras?.map((key, value) => MapEntry(key, value.toJson())),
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
    int? quantity,
    double? unitPrice,
    double? price,
    Map<String, ClientOrderExtra>? extras,
  }) {
    return ClientOrderItem(
      orderItemId: orderItemId ?? this.orderItemId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      productImage: productImage ?? this.productImage,
      businessOwnerId: businessOwnerId ?? this.businessOwnerId,
      businessName: businessName ?? this.businessName,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
      price: price ?? this.price,
      extras: extras ?? this.extras,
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
  final double unitPrice;
  final double price;

  const ClientOrderExtra({
    required this.orderItemId,
    required this.productId,
    required this.productName,
    required this.productImage,
    required this.quantity,
    required this.unitPrice,
    required this.price,
  });

  factory ClientOrderExtra.fromJson(Map<String, dynamic> json) {
    return ClientOrderExtra(
      orderItemId: json['order_item_id'] as int? ?? 0,
      productId: json['product_id'] as int? ?? 0,
      productName: json['product_name'] as String? ?? 'Unknown Extra',
      productImage: json['product_image'] as String? ?? '',
      quantity: json['quantity'] as int? ?? 0,
      unitPrice: double.tryParse(json['unit_price']?.toString() ?? '0') ?? 0.0,
      price: double.tryParse(json['price']?.toString() ?? '0') ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'order_item_id': orderItemId,
    'product_id': productId,
    'product_name': productName,
    'product_image': productImage,
    'quantity': quantity,
    'unit_price': unitPrice.toStringAsFixed(2),
    'price': price.toStringAsFixed(2),
  };

  // Calculate extra subtotal
  double get subtotal => price; // Price already includes quantity

  ClientOrderExtra copyWith({
    int? orderItemId,
    int? productId,
    String? productName,
    String? productImage,
    int? quantity,
    double? unitPrice,
    double? price,
  }) {
    return ClientOrderExtra(
      orderItemId: orderItemId ?? this.orderItemId,
      productId: productId ?? this.productId,
      productName: productName ?? this.productName,
      productImage: productImage ?? this.productImage,
      quantity: quantity ?? this.quantity,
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
    return DeliveryDriver(
      id: json['id'] as int,
      name: json['name'] as String,
      phone: json['phone']?.toString() ?? json['number_phone']?.toString(),
      isActive: (json['is_active'] as int) == 1,
      avatar: json['avatar'] as String?,
      isRated: json['is_rated'] as bool? ?? false,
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
