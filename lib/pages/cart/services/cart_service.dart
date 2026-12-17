// lib/pages/cart/services/cart_service.dart
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:food_app/utils/whole_dirham.dart';
import 'package:food_app/core/cart_storage.dart';
import 'package:food_app/services/analytics_service.dart';

class CartService extends ChangeNotifier {
  final Map<String, Map<String, dynamic>> _cartItems = {};

  int _readQuantity(dynamic value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    final parsed = int.tryParse(value?.toString() ?? '');
    return parsed ?? fallback;
  }

  Map<String, Map<String, dynamic>> get cartItems => Map.from(_cartItems);
  
  bool get isEmpty => _cartItems.isEmpty;
  int get itemCount => _cartItems.length;

int get totalItems {
  int total = 0;

  _cartItems.forEach((key, item) {
    final quantity = _readQuantity(item['quantity']);
    total += quantity;
  });

  return total;
}

  static bool itemIsVariablePrice(Map<String, dynamic>? item) {
    if (item == null) return false;
    final raw = item['is_variable_price'];
    if (raw is bool) return raw;
    final s = raw?.toString().toLowerCase().trim();
    if (s == '1' || s == 'true' || s == 'yes') return true;
    if (s == '0' || s == 'false' || s == 'no') return false;

    // Fallback only when the flag was never saved: require an explicit kg unit
    // (do NOT treat empty/null unit as kg — that blocked normal checkout).
    final unit = item['unit']?.toString().toLowerCase().trim() ?? '';
    if (unit.isEmpty) return false;
    final isKg = unit == 'kg' ||
        unit == 'kgs' ||
        unit == 'كيلو' ||
        unit == 'كغ' ||
        unit == 'كلغ';
    if (!isKg) return false;
    final price = double.tryParse(item['price']?.toString() ?? '') ?? 0;
    final finalPrice =
        double.tryParse(item['final_price']?.toString() ?? '') ?? price;
    return price <= 0 && finalPrice <= 0;
  }

  /// Weighables (no fixed MAD) — must go through service request, not order.
  List<Map<String, dynamic>> get variablePriceItems {
    final out = <Map<String, dynamic>>[];
    _cartItems.forEach((key, item) {
      if (itemIsVariablePrice(item)) {
        out.add({
          ...Map<String, dynamic>.from(item),
          'unique_key': key,
        });
      }
    });
    return out;
  }

  List<Map<String, dynamic>> get fixedPriceItems {
    final out = <Map<String, dynamic>>[];
    _cartItems.forEach((key, item) {
      if (!itemIsVariablePrice(item)) {
        out.add({
          ...Map<String, dynamic>.from(item),
          'unique_key': key,
        });
      }
    });
    return out;
  }

  bool get hasVariablePriceItems => variablePriceItems.isNotEmpty;
  bool get hasFixedPriceItems => fixedPriceItems.isNotEmpty;
  bool get hasOnlyVariablePriceItems =>
      hasVariablePriceItems && !hasFixedPriceItems;

  /// Checkout UI: all cart lines (fixed + prepaid budgets).
  Map<String, List<Map<String, dynamic>>> get groupedFixedCartItems {
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    _cartItems.forEach((key, item) {
      final businessOwnerId =
          item['business_owner_id']?.toString() ?? 'unknown';
      final itemWithTotal = Map<String, dynamic>.from(item);
      itemWithTotal['unique_key'] = key;
      itemWithTotal['uniqueKey'] = key;
      itemWithTotal['totalPrice'] = _calculateItemTotalPrice(item);
      grouped.putIfAbsent(businessOwnerId, () => []).add(itemWithTotal);
    });
    return grouped;
  }

  Future<void> removeKeys(Iterable<String> keys) async {
    var changed = false;
    for (final key in keys) {
      if (_cartItems.remove(key) != null) changed = true;
    }
    if (!changed) return;
    _markMutated();
    await saveCart(_cartItems);
    notifyListeners();
  }

  Future<void> removeVariablePriceItems() async {
    final keys = variablePriceItems
        .map((e) => e['unique_key']?.toString() ?? '')
        .where((k) => k.isNotEmpty);
    await removeKeys(keys);
  }
  double get subtotal {
    double total = 0.0;
    _cartItems.forEach((key, item) {
      total += _calculateItemTotalPrice(item);
    });
    return total;
  }

  // ✅ Group cart items by business owner
  Map<String, List<Map<String, dynamic>>> get groupedCartItems {
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    
    _cartItems.forEach((key, item) {
      final businessOwnerId = item['business_owner_id']?.toString() ?? 'unknown';
      
      // Calculate total price including extras for this item
      final double totalPrice = _calculateItemTotalPrice(item);
      
      // Create a copy of the item with additional calculated fields
      final itemWithTotal = Map<String, dynamic>.from(item);
      itemWithTotal['unique_key'] = key;
      itemWithTotal['totalPrice'] = totalPrice;
      
      if (!grouped.containsKey(businessOwnerId)) {
        grouped[businessOwnerId] = [];
      }
      
      grouped[businessOwnerId]!.add(itemWithTotal);
    });
    
    return grouped;
  }

  double _calculateItemTotalPrice(Map<String, dynamic> item) {
    double total = 0.0;

    final price = double.tryParse(
          (item['budget_amount'] ?? item['final_price'] ?? item['price'])
                  ?.toString() ??
              '0.0',
        ) ??
        0.0;
    final quantity = _readQuantity(item['quantity'], fallback: 1);
    total += wholeDirham(price) * quantity;

    // Extras prices
    final selectedExtras = item['selected_extras'] as List<dynamic>?;
    if (selectedExtras != null && selectedExtras.isNotEmpty) {
      for (final extra in selectedExtras) {
        final extraMap = extra is Map<String, dynamic>
            ? extra
            : Map<String, dynamic>.from(extra as Map);
        final bool hasOffer = () {
          final dynamic flag = extraMap['has_offer'];
          if (flag is bool) return flag;
          if (flag is num) return flag != 0;
          if (flag is String) {
            final normalized = flag.toLowerCase().trim();
            return normalized == '1' ||
                normalized == 'true' ||
                normalized == 'yes';
          }
          return double.tryParse(extraMap['discount_amount']?.toString() ?? '0') !=
              0;
        }();
        final extraPrice = hasOffer && extraMap['final_price'] != null
            ? double.tryParse(extraMap['final_price']?.toString() ?? '0.0') ??
                0.0
            : double.tryParse(extraMap['price']?.toString() ?? '0.0') ?? 0.0;
        final extraQuantity = _readQuantity(extra['quantity'], fallback: 1);
        total += wholeDirham(extraPrice) * extraQuantity;
      }
    }

    return total;
  }

  int getItemQuantity(String productId, String businessOwnerId) {
    final uniqueKey = '${productId}_$businessOwnerId';
    return _readQuantity(_cartItems[uniqueKey]?['quantity']);
  }

  int getPackQuantity(String packId, String businessOwnerId) {
    final uniqueKey = 'pack_${packId}_$businessOwnerId';
    return _readQuantity(_cartItems[uniqueKey]?['quantity']);
  }

  // ✅ NEW: Check if product is in cart
  bool isProductInCart(String productId, String businessOwnerId) {
    final uniqueKey = '${productId}_$businessOwnerId';
    return _cartItems.containsKey(uniqueKey);
  }

  // ✅ NEW: Get item with extras for modal
  Map<String, dynamic>? getItemWithExtras(String productId, String businessOwnerId) {
    final uniqueKey = '${productId}_$businessOwnerId';
    if (_cartItems.containsKey(uniqueKey)) {
      return Map<String, dynamic>.from(_cartItems[uniqueKey]!);
    }
    return null;
  }

  // ✅ NEW: Get number of unique shops/restaurants in cart
  /// Returns the number of unique business owners (shops) in the cart
  /// Used for calculating delivery fees (9 MAD base + 3 MAD per additional shop)
  int getNumberOfShops() {
    final Set<String> uniqueBusinessOwnerIds = {};
    
    for (var item in _cartItems.values) {
      final businessOwnerId = item['business_owner_id']?.toString();
      if (businessOwnerId != null && businessOwnerId.isNotEmpty) {
        uniqueBusinessOwnerIds.add(businessOwnerId);
      }
    }
    
    return uniqueBusinessOwnerIds.length;
  }

  List<int> getBusinessOwnerIds() {
    final Set<int> ids = {};
    for (var item in _cartItems.values) {
      final id = int.tryParse(item['business_owner_id']?.toString() ?? '');
      if (id != null) ids.add(id);
    }
    return ids.toList();
  }

  /// Product total per store, after item offers. Fees are not included.
  List<Map<String, dynamic>> storeProductSubtotals() {
    final totals = <int, double>{};
    final names = <int, String>{};
    for (final item in _cartItems.values) {
      final id = int.tryParse(item['business_owner_id']?.toString() ?? '');
      if (id == null) continue;
      totals[id] = (totals[id] ?? 0) + _calculateItemTotalPrice(item);
      final name = (item['restaurantName'] ?? item['business_name'] ?? '')
          .toString()
          .trim();
      if (name.isNotEmpty) names[id] = name;
    }
    return [
      for (final entry in totals.entries)
        {
          'business_owner_id': entry.key,
          'subtotal': entry.value,
          if ((names[entry.key] ?? '').isNotEmpty)
            'store_name': names[entry.key],
        },
    ];
  }

  /// Shops that have at least one prepaid budget (non-priced) line.
  List<int> getVariableBusinessOwnerIds() {
    return getVariableItemCountsByShop().keys.toList();
  }

  /// shop_id → count of budget / non-priced items (qty summed per line).
  Map<int, int> getVariableItemCountsByShop() {
    final Map<int, int> counts = {};
    for (var item in _cartItems.values) {
      if (!itemIsVariablePrice(item)) continue;
      final id = int.tryParse(item['business_owner_id']?.toString() ?? '');
      if (id == null) continue;
      final qty = int.tryParse(item['quantity']?.toString() ?? '1') ?? 1;
      counts[id] = (counts[id] ?? 0) + (qty < 1 ? 1 : qty);
    }
    return counts;
  }

  Future<void>? _initFuture;
  bool _initialized = false;
  /// Bumps on any in-memory cart write so a late disk load cannot wipe it.
  int _mutationEpoch = 0;

  /// Await disk hydrate (safe to call repeatedly).
  Future<void> ensureInitialized() {
    return _initFuture ??= _doInitialize();
  }

  Future<void> _doInitialize() async {
    final epochAtStart = _mutationEpoch;
    final loadedCart = await loadCart();
    // A write (or clear) happened while prefs were loading — keep memory; disk
    // already got the newer saveCart from that write.
    if (_mutationEpoch != epochAtStart) {
      _initialized = true;
      notifyListeners();
      return;
    }
    _cartItems
      ..clear()
      ..addAll(loadedCart);
    _initialized = true;
    notifyListeners();
  }

  bool get isInitialized => _initialized;

  void _markMutated() => _mutationEpoch++;

  Future<void> initializeCart() => ensureInitialized();

Future<void> addItem(Map<String, dynamic> product, {int quantity = 1}) async {
  final String productId = product['id'].toString();
  final String businessOwnerId = product['business_owner_id']?.toString() ?? '1';
  final bool isVariable = () {
    final raw = product['is_variable_price'];
    if (raw is bool) return raw;
    final s = raw?.toString().toLowerCase().trim();
    return s == '1' || s == 'true' || s == 'yes';
  }();
  final double budgetAmount = double.tryParse(
        (product['budget_amount'] ?? product['price'])?.toString() ?? '0',
      ) ??
      0.0;
  final String uniqueKey = isVariable && budgetAmount > 0
      ? '${productId}_${businessOwnerId}_b${budgetAmount.toStringAsFixed(2)}'
      : '${productId}_$businessOwnerId';
  
  final double price = isVariable
      ? budgetAmount
      : (double.tryParse(product['price']?.toString() ?? '0.0') ?? 0.0);
  final String productName = product['product_name'] ?? product['name'] ?? 'Unknown Product';
  final String imageUrl = product['product_image']?.toString() ?? product['image']?.toString() ?? '';
  final String restaurantName = product['restaurantName'] ?? '';
  
  // ✅ NEW: Extract restaurant images and data
  final String? shopAvatar = product['shop_avatar']?.toString();
  final String? shopCover = product['shop_cover']?.toString();
  final double shopRating = double.tryParse(product['shop_rating']?.toString() ?? '0.0') ?? 0.0;
  final String? shopDescription = product['shop_description']?.toString();
  final String? shopLocation = product['shop_location']?.toString();
  final String? shopPhone = product['shop_phone']?.toString();
  final String businessType = product['business_type']?.toString() ?? 'store';
  
  
  if (_cartItems.containsKey(uniqueKey)) {
    // Update existing item — keep / refresh weighable flags.
    final currentQuantity = _readQuantity(_cartItems[uniqueKey]!['quantity']);
    _cartItems[uniqueKey]!['quantity'] = currentQuantity + quantity;
    if (product.containsKey('is_variable_price')) {
      _cartItems[uniqueKey]!['is_variable_price'] = product['is_variable_price'];
    }
    if (product.containsKey('unit')) {
      _cartItems[uniqueKey]!['unit'] = product['unit'];
    }
    if (imageUrl.trim().isNotEmpty) {
      _cartItems[uniqueKey]!['image'] = imageUrl;
    }
    if (isVariable && budgetAmount > 0) {
      _cartItems[uniqueKey]!['budget_amount'] = budgetAmount;
      _cartItems[uniqueKey]!['price'] = budgetAmount;
      _cartItems[uniqueKey]!['final_price'] = budgetAmount;
      _cartItems[uniqueKey]!['base_price'] = budgetAmount;
    }
  } else {
    // Add new item
    _cartItems[uniqueKey] = {
      'id': productId,
      'product_name': productName,
      'price': price,
      'quantity': quantity,
      'image': imageUrl,
      'restaurantName': restaurantName,
      'business_owner_id': businessOwnerId,
      'selected_extras': product['selected_extras'] ?? [],
      'is_variable_price': product['is_variable_price'] ?? false,
      'unit': product['unit'],
      if (isVariable) 'budget_amount': budgetAmount,
      // offer snapshot
      'has_offer': product['has_offer'] ?? false,
      'discount_amount': product['discount_amount'] ?? 0,
      'final_price': product['final_price'] ?? price,
      'base_price': product['base_price'] ?? price,
      'applied_offer_id': product['applied_offer_id'],
      'offer': product['offer'],
      // ✅ NEW: Store restaurant data
      'shop_avatar': shopAvatar,
      'shop_cover': shopCover,
      'shop_rating': shopRating,
      'shop_description': shopDescription,
      'shop_location': shopLocation,
      'shop_phone': shopPhone,
      'business_type': businessType,
      'opening_time': product['opening_time']?.toString(),
      'closing_time': product['closing_time']?.toString(),
      // Used by "You might also like" complementary suggestions.
      if (product['category_id'] != null) 'category_id': product['category_id'],
      if (product['category_name'] != null)
        'category_name': product['category_name']?.toString(),
      if (product['parent_category_name'] != null)
        'parent_category_name': product['parent_category_name']?.toString(),
    };
  }

  _markMutated();
  await saveCart(_cartItems);
  notifyListeners();
  AppAnalytics.addToCart(
    productId: productId,
    shopId: businessOwnerId,
    quantity: quantity,
    price: price,
    source: product['analytics_source']?.toString() ?? 'cart',
  );
}

Future<void> addPackItem(Map<String, dynamic> pack, {int quantity = 1}) async {
  final String packId = (pack['pack_id'] ?? pack['id']).toString();
  final String businessOwnerId =
      (pack['business_owner_id'] ?? pack['owner_id'] ?? '1').toString();
  final String uniqueKey = 'pack_${packId}_$businessOwnerId';

  final double price =
      double.tryParse((pack['pack_price'] ?? pack['final_price'] ?? pack['price'])?.toString() ?? '0.0') ?? 0.0;
  final String packName =
      (pack['pack_name'] ?? pack['name'] ?? 'Unknown Pack').toString();
  final String imageUrl =
      (pack['pack_image'] ?? pack['image'] ?? '').toString();
  final String restaurantName =
      (pack['restaurantName'] ?? pack['business_name'] ?? '').toString();

  final String? shopAvatar = pack['shop_avatar']?.toString();
  final String? shopCover = pack['shop_cover']?.toString();
  final double shopRating =
      double.tryParse(pack['shop_rating']?.toString() ?? '0.0') ?? 0.0;
  final String? shopDescription = pack['shop_description']?.toString();
  final String? shopLocation = pack['shop_location']?.toString();
  final String? shopPhone = pack['shop_phone']?.toString();
  final String businessType = pack['business_type']?.toString() ?? 'store';

  if (_cartItems.containsKey(uniqueKey)) {
    final currentQuantity = _readQuantity(_cartItems[uniqueKey]!['quantity']);
    _cartItems[uniqueKey]!['quantity'] = currentQuantity + quantity;
  } else {
    _cartItems[uniqueKey] = {
      'id': packId,
      'pack_id': int.tryParse(packId),
      'item_type': 'pack',
      'product_name': packName,
      'price': price,
      'quantity': quantity,
      'image': imageUrl,
      'restaurantName': restaurantName,
      'business_owner_id': businessOwnerId,
      'selected_extras': <dynamic>[],
      'shop_avatar': shopAvatar,
      'shop_cover': shopCover,
      'shop_rating': shopRating,
      'shop_description': shopDescription,
      'shop_location': shopLocation,
      'shop_phone': shopPhone,
      'business_type': businessType,
      'opening_time': pack['opening_time']?.toString(),
      'closing_time': pack['closing_time']?.toString(),
    };
  }

  _markMutated();
  await saveCart(_cartItems);
  notifyListeners();
  AppAnalytics.addToCart(
    productId: packId,
    shopId: businessOwnerId,
    quantity: quantity,
    price: price,
    source: pack['analytics_source']?.toString() ?? 'pack',
    isPack: true,
  );
}

  // ✅ NEW: Update item with complete data (for modal updates)
  Future<void> updateItemWithData(String uniqueKey, Map<String, dynamic> itemData) async {
    _cartItems[uniqueKey] = Map<String, dynamic>.from(itemData);
    _markMutated();
    await saveCart(_cartItems);
    notifyListeners();
  }

  Future<void> increaseQuantity(String uniqueKey) async {
    if (!_cartItems.containsKey(uniqueKey)) return;
    if (itemIsVariablePrice(_cartItems[uniqueKey]!)) return;
    final currentQuantity = _readQuantity(_cartItems[uniqueKey]!['quantity']);
    _cartItems[uniqueKey]!['quantity'] = currentQuantity + 1;
    _markMutated();
    await saveCart(_cartItems);
    notifyListeners();
  }

  Future<void> decreaseQuantity(String uniqueKey) async {
    if (!_cartItems.containsKey(uniqueKey)) return;
    // Budget lines: remove on decrease (qty is always 1).
    if (itemIsVariablePrice(_cartItems[uniqueKey]!)) {
      await removeItem(uniqueKey);
      return;
    }
    final currentQuantity = _readQuantity(_cartItems[uniqueKey]!['quantity']);
    if (currentQuantity > 1) {
      _cartItems[uniqueKey]!['quantity'] = currentQuantity - 1;
    } else {
      _cartItems.remove(uniqueKey);
    }
    _markMutated();
    await saveCart(_cartItems);
    notifyListeners();
  }

  Future<void> removeItem(String uniqueKey) async {
    final removed = _cartItems[uniqueKey];
    _cartItems.remove(uniqueKey);
    _markMutated();
    await saveCart(_cartItems);
    notifyListeners();
    if (removed != null) {
      AppAnalytics.removeFromCart(
        productId: removed['id'] ?? removed['pack_id'],
        shopId: removed['business_owner_id'],
      );
    }
  }

  Future<void> clearCart() async {
    _cartItems.clear();
    _markMutated();
    await clearCartStorage();
    notifyListeners();
  }

  // ✅ Convert cart to order format that backend expects
  Map<String, dynamic> toOrderFormat({String? promoCode}) {
    final List<Map<String, dynamic>> orderProducts = [];
    final List<Map<String, dynamic>> orderPacks = [];

    for (final item in _cartItems.values) {
      final quantity = int.tryParse(item['quantity']?.toString() ?? '1') ?? 1;
      final businessOwnerId =
          int.tryParse(item['business_owner_id']?.toString() ?? '1') ?? 1;

      final isPack =
          item['pack_id'] != null ||
          (item['item_type']?.toString().toLowerCase() == 'pack');

      if (isPack) {
        final packId = int.tryParse(
          (item['pack_id'] ?? item['id'])?.toString() ?? '0',
        );
        if (packId != null && packId > 0) {
          orderPacks.add({
            'pack_id': packId,
            'business_owner_id': businessOwnerId,
            'quantity': quantity,
          });
        }
        continue;
      }

      final productId = int.tryParse(item['id']?.toString() ?? '0');
      if (productId == null || productId <= 0) {
        continue;
      }

      final Map<String, dynamic> mainProduct = {
        'product_id': productId,
        'quantity': quantity,
        'business_owner_id': businessOwnerId,
      };

      if (itemIsVariablePrice(item)) {
        final budget = double.tryParse(
              (item['budget_amount'] ?? item['price'])?.toString() ?? '0',
            ) ??
            0;
        if (budget <= 0) continue;
        mainProduct['budget_amount'] = budget;
        mainProduct['quantity'] = 1;
      } else {
        // Add extras if they exist
        final selectedExtras = item['selected_extras'] as List<dynamic>?;
        if (selectedExtras != null && selectedExtras.isNotEmpty) {
          final extrasList = selectedExtras
              .map((extra) {
                return {
                  'product_id': int.tryParse(extra['id'].toString()) ?? 0,
                  'quantity': extra['quantity'] ?? 1,
                };
              })
              .where((extra) => (extra['product_id'] as int) > 0)
              .toList();

          if (extrasList.isNotEmpty) {
            mainProduct['extras'] = extrasList;
          }
        }
      }

      orderProducts.add(mainProduct);
    }

    final payload = <String, dynamic>{
      if (orderProducts.isNotEmpty) 'products': orderProducts,
      if (orderPacks.isNotEmpty) 'packs': orderPacks,
    };

    final normalizedPromo = promoCode?.trim();
    if (normalizedPromo != null && normalizedPromo.isNotEmpty) {
      payload['promo_code'] = normalizedPromo;
    }

    return payload;
  }
  
}