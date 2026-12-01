// lib/pages/restaurant_profile/widgets/product_modal.dart
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';
import 'package:http/http.dart' as http;
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/widgets/favorites/favorite_heart_button.dart';
import 'package:food_app/services/analytics_service.dart';

class ProductModal extends ConsumerStatefulWidget {
  final Map<String, dynamic> product;
  final Shop shop;
  /// Cart "You might also like" can still add when the shop is closed.
  final bool allowWhenClosed;

  const ProductModal({
    super.key,
    required this.product,
    required this.shop,
    this.allowWhenClosed = false,
  });

  @override
  ConsumerState<ProductModal> createState() => _ProductModalState();
}

class _ProductModalState extends ConsumerState<ProductModal>
    with SingleTickerProviderStateMixin {
  int _quantity = 1;
  bool _isBusinessOpen = true;
  final Map<String, int> _selectedExtras = {};
  final ScrollController _scrollController = ScrollController();
  bool _showHeader = false;
  late AnimationController _animationController;
  late Animation<double> _headerAnimation;
  bool _hasLoadedExistingState = false;
  bool _isUpdatingCart = false;
  bool _isProductInCart = false;

  /// Prepaid MAD budget for non-priced products (null until user picks).
  double? _selectedBudget;
  bool _customBudgetMode = false;
  final TextEditingController _customBudgetCtrl = TextEditingController();

  List<double> get _budgetPresets => productBudgetPresets(widget.product);
  bool get _isVariable => productIsVariablePrice(widget.product);

  @override
  void initState() {
    super.initState();
    _checkBusinessHours();
    _initializeExtras();

    AppAnalytics.productModalOpen(
      productId: widget.product['id'],
      shopId: widget.shop.id,
      source: widget.product['analytics_source']?.toString() ?? 'modal',
      hasOffer: widget.product['has_offer'] == true ||
          widget.product['has_offer']?.toString() == '1',
    );

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _headerAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );

    _scrollController.addListener(() {
      final shouldShowHeader = _scrollController.offset > 30;
      if (shouldShowHeader != _showHeader) {
        setState(() {
          _showHeader = shouldShowHeader;
        });

        if (_showHeader) {
          _animationController.forward();
        } else {
          _animationController.reverse();
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasLoadedExistingState) {
      _loadExistingProductState();
      _hasLoadedExistingState = true;
    }
  }

  void _checkBusinessHours() {
    setState(() {
      _isBusinessOpen = widget.allowWhenClosed || widget.shop.isOpen;
    });
  }

  void _initializeExtras() {
    final childProducts = widget.product['child_products'];
    if (childProducts != null && childProducts is List) {
      for (final extra in childProducts) {
        _selectedExtras[extra['id'].toString()] = 0;
      }
    }
  }

  void _loadExistingProductState() {
    final cartService = ref.read(cartServiceProvider);
    final productId = widget.product['id'].toString();
    final businessOwnerId = widget.shop.id.toString();

    setState(() {
      _isProductInCart = cartService.isProductInCart(
        productId,
        businessOwnerId,
      );
    });

    final existingItem = cartService.getItemWithExtras(
      productId,
      businessOwnerId,
    );

    if (existingItem != null) {
      final existingQuantity =
          int.tryParse(existingItem['quantity']?.toString() ?? '') ?? 1;
      setState(() {
        _quantity = existingQuantity < 1 ? 1 : existingQuantity;
      });

      final selectedExtras = existingItem['selected_extras'] as List<dynamic>?;
      if (selectedExtras != null && selectedExtras.isNotEmpty) {
        for (final extra in selectedExtras) {
          final extraId = extra['id'].toString();
          final quantity = extra['quantity'] ?? 1;
          if (_selectedExtras.containsKey(extraId)) {
            setState(() {
              _selectedExtras[extraId] = quantity;
            });
          }
        }
      }
    }
  }

  bool _hasExtras() {
    final childProducts = widget.product['child_products'];
    return childProducts != null &&
        childProducts is List &&
        childProducts.isNotEmpty;
  }

  List<dynamic> _getExtras() {
    return widget.product['child_products'] ?? [];
  }

  double _parsePrice(dynamic value) {
    return double.tryParse(value?.toString() ?? '0.0') ?? 0.0;
  }

  double _getBasePrice() {
    // Trust final_price even when 0 (100% off). Only fall back if no offer.
    if (_hasOffer() && widget.product['final_price'] != null) {
      return _parsePrice(widget.product['final_price']);
    }
    final finalPrice = _parsePrice(widget.product['final_price']);
    if (finalPrice > 0) return finalPrice;
    return _parsePrice(widget.product['price']);
  }

  double _getOriginalPrice() {
    final basePrice = _parsePrice(widget.product['base_price']);
    if (basePrice > 0) return basePrice;
    return _parsePrice(widget.product['price']);
  }

  bool _itemHasOffer(Map<String, dynamic> item) {
    final dynamic flag = item['has_offer'];
    if (flag is bool) return flag;
    if (flag is num) return flag != 0;
    if (flag is String) {
      final normalized = flag.toLowerCase().trim();
      return normalized == '1' || normalized == 'true' || normalized == 'yes';
    }
    return _parsePrice(item['discount_amount']) > 0;
  }

  double _getItemSellingPrice(Map<String, dynamic> item) {
    if (_itemHasOffer(item) && item['final_price'] != null) {
      return _parsePrice(item['final_price']);
    }
    final finalPrice = _parsePrice(item['final_price']);
    if (finalPrice > 0) return finalPrice;
    return _parsePrice(item['price']);
  }

  double _getItemOriginalPrice(Map<String, dynamic> item) {
    final basePrice = _parsePrice(item['base_price']);
    if (basePrice > 0) return basePrice;
    return _parsePrice(item['price']);
  }

  Map<String, dynamic>? _getItemOfferData(Map<String, dynamic> item) {
    final offer = item['offer'];
    if (offer is Map<String, dynamic>) return offer;
    if (offer is Map) return Map<String, dynamic>.from(offer);
    return null;
  }

  Widget _buildExtraOfferChip(Map<String, dynamic> extra) {
    final offerData = _getItemOfferData(extra);
    final offerType = offerData?['type']?.toString() ?? 'percent';
    final offerValue =
        double.tryParse(offerData?['value']?.toString() ?? '0') ?? 0;
    final discountAmount = _parsePrice(extra['discount_amount']);
    final basePrice = _getItemOriginalPrice(extra);
    final finalPrice = _getItemSellingPrice(extra);

    String label;
    if (offerType == 'percent' && offerValue > 0) {
      label = '-${offerValue.toStringAsFixed(0)}%';
    } else if (offerType == 'fixed' && offerValue > 0) {
      label = '-${offerValue.toStringAsFixed(2)} ${'common.currency'.tr()}';
    } else if (discountAmount > 0) {
      label = '-${discountAmount.toStringAsFixed(2)} ${'common.currency'.tr()}';
    } else if (basePrice > 0 && finalPrice < basePrice) {
      final computedPercent = ((basePrice - finalPrice) / basePrice) * 100;
      label = '-${computedPercent.toStringAsFixed(0)}%';
    } else {
      return const SizedBox.shrink();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primary],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  bool _hasOffer() {
    final dynamic flag = widget.product['has_offer'];
    if (flag is bool) return flag;
    if (flag is num) return flag != 0;
    if (flag is String) {
      final normalized = flag.toLowerCase().trim();
      return normalized == '1' || normalized == 'true' || normalized == 'yes';
    }
    return _parsePrice(widget.product['discount_amount']) > 0;
  }

  /// Returns the embedded offer object the backend attaches per-product
  Map<String, dynamic>? _getOfferData() {
    final offer = widget.product['offer'];
    if (offer is Map<String, dynamic>) return offer;
    if (offer is Map) return Map<String, dynamic>.from(offer);
    return null;
  }

  Widget _buildOfferBanner() {
    if (!_hasOffer()) return const SizedBox.shrink();

    final discountAmount = _parsePrice(widget.product['discount_amount']);
    final basePrice = _parsePrice(
      widget.product['base_price'].toString().isEmpty
          ? widget.product['price']
          : widget.product['base_price'],
    );
    final finalPrice = _getBasePrice();

    final offerData = _getOfferData();
    final offerName = offerData?['name']?.toString() ?? '';
    final offerType = offerData?['type']?.toString() ?? 'percent';
    final offerValue =
        double.tryParse(offerData?['value']?.toString() ?? '0') ?? 0;

    String discountLabel;
    if (offerType == 'percent' && offerValue > 0) {
      discountLabel = '-${offerValue.toStringAsFixed(0)}%';
    } else if (discountAmount > 0) {
      discountLabel =
          '-${discountAmount.toStringAsFixed(2)} ${'common.currency'.tr()}';
    } else {
      discountLabel = 'common.offers'.tr();
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.primary, AppColors.primary],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.25),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.local_offer_rounded, color: Colors.white, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  offerName.isNotEmpty
                      ? offerName
                      : 'common.special_offer'.tr(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                if (basePrice > finalPrice)
                  Text(
                    '${'common.original'.tr()}: ${basePrice.toStringAsFixed(2)} ${'common.currency'.tr()}',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 12,
                      decoration: TextDecoration.lineThrough,
                      decorationColor: Colors.white.withOpacity(0.8),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              discountLabel,
              style: const TextStyle(
                color: AppColors.primary,
                fontWeight: FontWeight.w900,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  double _getExtraPrice(String extraId) {
    final extras = _getExtras();
    final extra = extras.firstWhere(
      (e) => e['id'].toString() == extraId,
      orElse: () => {},
    );
    if (extra is Map<String, dynamic>) {
      return _getItemSellingPrice(extra);
    }
    if (extra is Map) {
      return _getItemSellingPrice(Map<String, dynamic>.from(extra));
    }
    return 0.0;
  }

  double _getTotalPrice() {
    if (_isVariable) {
      return _resolvedBudgetAmount() ?? 0;
    }
    // Main product price scales with main quantity.
    double total = _getBasePrice() * _quantity;

    _selectedExtras.forEach((extraId, quantity) {
      if (quantity > 0) {
        total += _getExtraPrice(extraId) * quantity;
      }
    });

    return total;
  }

  double? _resolvedBudgetAmount() {
    if (!_isVariable) return null;
    if (_customBudgetMode) {
      final n = double.tryParse(
        _customBudgetCtrl.text.trim().replaceAll(',', '.'),
      );
      if (n != null && n > 0) return n;
      return null;
    }
    return _selectedBudget;
  }

  int _getSelectedExtrasCount() {
    return _selectedExtras.values.where((quantity) => quantity > 0).length;
  }

  int _getTotalExtrasQuantity() {
    return _selectedExtras.values.fold(0, (sum, quantity) => sum + quantity);
  }

  bool _canSelectMoreExtras() {
    return _getTotalExtrasQuantity() < 5;
  }

  bool _canIncreaseExtra(String extraId) {
    final currentQuantity = _selectedExtras[extraId] ?? 0;
    return _canSelectMoreExtras() && currentQuantity < 5;
  }

  void _toggleExtra(String extraId) {
    if (!_selectedExtras.containsKey(extraId)) return;

    final currentQuantity = _selectedExtras[extraId] ?? 0;

    if (currentQuantity > 0) {
      setState(() {
        _selectedExtras[extraId] = 0;
      });
    } else if (_canSelectMoreExtras()) {
      setState(() {
        _selectedExtras[extraId] = 1;
      });
    }
  }

  void _increaseExtraQuantity(String extraId) {
    if (_canIncreaseExtra(extraId)) {
      setState(() {
        _selectedExtras[extraId] = (_selectedExtras[extraId] ?? 0) + 1;
      });
    }
  }

  void _decreaseExtraQuantity(String extraId) {
    final currentQuantity = _selectedExtras[extraId] ?? 0;
    if (currentQuantity > 1) {
      setState(() {
        _selectedExtras[extraId] = currentQuantity - 1;
      });
    } else if (currentQuantity == 1) {
      setState(() {
        _selectedExtras[extraId] = 0;
      });
    }
  }

  Future<void> _updateCart() async {
    if (!_isBusinessOpen || _isUpdatingCart) return;

    setState(() {
      _isUpdatingCart = true;
    });

    try {
      final cartService = ref.read(cartServiceProvider);
      final productId = widget.product['id'].toString();
      final businessOwnerId = widget.shop.id.toString();

      if (_isVariable) {
        final budget = _resolvedBudgetAmount();
        if (budget == null || budget <= 0) {
          if (mounted) {
            setState(() => _isUpdatingCart = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(variablePriceLabel()),
              ),
            );
          }
          return;
        }

        final uniqueKey =
            '${productId}_${businessOwnerId}_b${budget.toStringAsFixed(2)}';
        if (_quantity == 0) {
          await cartService.removeItem(uniqueKey);
          if (mounted) Navigator.pop(context);
          return;
        }

        final itemData = {
          'id': productId,
          'product_name':
              widget.product['product_name'] ??
              widget.product['name'] ??
              tr('product_modal.unknown_product'),
          'price': budget,
          'budget_amount': budget,
          'quantity': 1,
          'image':
              widget.product['product_image']?.toString() ??
              widget.product['image']?.toString() ??
              '',
          'restaurantName': widget.shop.name,
          'business_owner_id': businessOwnerId,
          'selected_extras': <dynamic>[],
          'is_variable_price': true,
          'unit': productUnit(widget.product),
          'has_offer': false,
          'discount_amount': 0,
          'final_price': budget,
          'base_price': budget,
          'applied_offer_id': null,
          'offer': null,
          'shop_avatar': widget.shop.avatarImage,
          'shop_cover': widget.shop.coverImage,
          'shop_rating': widget.shop.rating,
          'shop_description': widget.shop.description,
          'shop_location': widget.shop.location,
          'shop_phone': widget.shop.phone,
          'business_type': widget.shop.businessType,
          'opening_time': widget.shop.openingTime,
          'closing_time': widget.shop.closingTime,
        };

        if (cartService.cartItems.containsKey(uniqueKey)) {
          await cartService.updateItemWithData(uniqueKey, itemData);
        } else {
          await cartService.addItem(itemData, quantity: 1);
        }
        if (mounted) Navigator.pop(context);
        return;
      }

      final uniqueKey = '${productId}_$businessOwnerId';

      if (_quantity == 0) {
        await cartService.removeItem(uniqueKey);
        if (mounted) {
          Navigator.pop(context);
        }
        return;
      }

      final selectedExtrasList = [];
      _selectedExtras.forEach((extraId, quantity) {
        if (quantity > 0) {
          final extra = _getExtras().firstWhere(
            (e) => e['id'].toString() == extraId,
            orElse: () => {},
          );
          if (extra.isNotEmpty) {
            final extraWithQuantity = Map<String, dynamic>.from(extra);
            extraWithQuantity['quantity'] = quantity;
            selectedExtrasList.add(extraWithQuantity);
          }
        }
      });

      final itemData = {
        'id': productId,
        'product_name':
            widget.product['product_name'] ??
            widget.product['name'] ??
            tr('product_modal.unknown_product'),
        'price': _getBasePrice(),
        'quantity': _quantity,
        'image':
            widget.product['product_image']?.toString() ??
            widget.product['image']?.toString() ??
            '',
        'restaurantName': widget.shop.name,
        'business_owner_id': businessOwnerId,
        'selected_extras': selectedExtrasList,
        'is_variable_price': false,
        'unit': productUnit(widget.product),
        'has_offer': widget.product['has_offer'] ?? false,
        'discount_amount': widget.product['discount_amount'] ?? 0,
        'final_price': widget.product['final_price'] ?? _getBasePrice(),
        'base_price': widget.product['base_price'] ?? _getBasePrice(),
        'applied_offer_id': widget.product['applied_offer_id'],
        'offer': widget.product['offer'],
        'shop_avatar': widget.shop.avatarImage,
        'shop_cover': widget.shop.coverImage,
        'shop_rating': widget.shop.rating,
        'shop_description': widget.shop.description,
        'shop_location': widget.shop.location,
        'shop_phone': widget.shop.phone,
        'business_type': widget.shop.businessType,
        'opening_time': widget.shop.openingTime,
        'closing_time': widget.shop.closingTime,
      };

      if (cartService.cartItems.containsKey(uniqueKey)) {
        await cartService.updateItemWithData(uniqueKey, itemData);
      } else {
        await cartService.addItem(itemData, quantity: _quantity);
        setState(() {
          _isProductInCart = true;
        });
      }

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
    } finally {
      if (mounted) {
        setState(() {
          _isUpdatingCart = false;
        });
      }
    }
  }

  String _getButtonText() {
    if (_quantity == 0) {
      return tr('common.remove');
    }

    if (_isProductInCart) {
      return tr('common.update');
    } else {
      return tr('common.add');
    }
  }

  String _buildProductShareUrl() {
    final productId = widget.product['id']?.toString() ?? '';
    return 'https://uniqque.app/open/${widget.shop.id}/product/$productId';
  }

  Future<XFile?> _downloadShareImage({
    required String? rawPath,
    required String fallbackName,
  }) async {
    final normalized = rawPath?.trim();
    if (normalized == null || normalized.isEmpty) return null;

    try {
      final imageUrl = ImageHelper.getImageUrl(normalized);
      final uri = Uri.tryParse(imageUrl);
      if (uri == null) return null;

      final response = await http.get(uri);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final bytes = response.bodyBytes;
      if (bytes.isEmpty) return null;

      final mime =
          response.headers['content-type']
                  ?.split(';')
                  .first
                  .trim()
                  .isNotEmpty ==
              true
          ? response.headers['content-type']!.split(';').first.trim()
          : 'image/jpeg';

      return XFile.fromData(
        Uint8List.fromList(bytes),
        mimeType: mime,
        name: fallbackName,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _shareProduct() async {
    final productId = widget.product['id']?.toString() ?? '';
    if (productId.isEmpty) return;

    final productName =
        widget.product['product_name']?.toString() ??
        widget.product['name']?.toString() ??
        tr('product_modal.product');
    final shareUrl = _buildProductShareUrl();
    final shareText = '$productName\n${widget.shop.name}\n$shareUrl';
    final sharePositionOrigin = _sharePositionOrigin();

    final imageRawPath =
        widget.product['product_image']?.toString() ??
        widget.product['image']?.toString();
    final imageFile = await _downloadShareImage(
      rawPath: imageRawPath,
      fallbackName: 'product_${widget.shop.id}_$productId.jpg',
    );

    if (imageFile != null) {
      await Share.shareXFiles(
        [imageFile],
        text: shareText,
        subject: productName,
        sharePositionOrigin: sharePositionOrigin,
      );
      return;
    }

    await Share.share(
      shareText,
      subject: productName,
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  Rect _sharePositionOrigin() {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox &&
        renderObject.hasSize &&
        renderObject.size.width > 0 &&
        renderObject.size.height > 0) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }

    final fallbackSize = MediaQuery.maybeOf(context)?.size ?? const Size(1, 1);
    return Rect.fromLTWH(fallbackSize.width / 2, fallbackSize.height / 2, 1, 1);
  }

  @override
  Widget build(BuildContext context) {
    final hasExtras = _hasExtras();
    final productName =
        widget.product['product_name'] ??
        widget.product['name'] ??
        tr('product_modal.product');
    final buttonText = _getButtonText();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GestureDetector(
        onTap: () => Navigator.pop(context),
        child: Container(
          color: Colors.black.withOpacity(0.5),
          child: GestureDetector(
            onTap: () {},
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.92,
                ),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Fixed Header with close button
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(24),
                        ),
                        boxShadow: _showHeader
                            ? [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.05),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            icon: const Icon(Icons.close, size: 22),
                            onPressed: () => Navigator.pop(context),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                          ),
                          IconButton(
                            tooltip: tr('common.share'),
                            icon: const Icon(Icons.share, size: 20),
                            onPressed: _shareProduct,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 36,
                              minHeight: 36,
                            ),
                          ),
                          FavoriteHeartButton(
                            type: 'product',
                            id: int.tryParse(
                                  widget.product['id']?.toString() ?? '',
                                ) ??
                                0,
                            storeId: widget.shop.id,
                            title: productName?.toString(),
                            subtitle: widget.shop.name,
                            image: widget.product['product_image']?.toString() ??
                                widget.product['image']?.toString(),
                            size: 20,
                            color: Colors.grey.shade700,
                          ),
                          if (_showHeader) ...[
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                productName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black87,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ] else
                            const Spacer(),
                        ],
                      ),
                    ),

                    // Scrollable Content
                    Flexible(
                      child: SingleChildScrollView(
                        controller: _scrollController,
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildImageSection(),
                            _buildTitleSection(),
                            _buildOfferBanner(),

                            if (hasExtras) ...[
                              _buildExtrasHeader(),
                              _buildExtrasList(),
                            ],

                            const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),

                    // Fixed Bottom Section
                    _buildBottomSection(buttonText),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildImageSection() {
    final imageUrl =
        widget.product['product_image']?.toString() ??
        widget.product['image']?.toString() ??
        '';
    final categoryName = widget.product['category_name'] ?? '';

    return Stack(
      children: [
        Container(
          height: 200,
          width: double.infinity,
          decoration: BoxDecoration(color: Colors.grey.shade100),
          child: CustomNetworkImage(
            imageUrl: imageUrl,
            width: double.infinity,
            height: 200,
            fit: BoxFit.contain,
            placeholder: 'restaurant',
          ),
        ),

        if (categoryName.isNotEmpty)
          Positioned(
            top: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.9),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                categoryName.toUpperCase(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildTitleSection() {
    final productName =
        widget.product['product_name'] ??
        widget.product['name'] ??
        tr('product_modal.product');
    final description = widget.product['description'] ?? '';
    final basePrice = _getBasePrice();

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  productName,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.black87,
                    height: 1.2,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (_isVariable)
                Flexible(
                  child: Text(
                    variablePriceLabel(unit: productUnit(widget.product)),
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                )
              else
                Text(
                  tr(
                    'product_modal.price_dh',
                    namedArgs: {'price': basePrice.toStringAsFixed(2)},
                  ),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
            ],
          ),

          if (_isVariable) ...[
            const SizedBox(height: 16),
            Text(
              tr('product_pricing.choose_budget'),
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade600,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final amount in _budgetPresets)
                  ChoiceChip(
                    label: Text(budgetAmountLabel(amount)),
                    selected:
                        !_customBudgetMode && _selectedBudget == amount,
                    onSelected: _isBusinessOpen
                        ? (_) => setState(() {
                              _customBudgetMode = false;
                              _selectedBudget = amount;
                              _customBudgetCtrl.clear();
                            })
                        : null,
                    selectedColor: AppColors.appBar,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ChoiceChip(
                  label: Text(tr('product_pricing.custom')),
                  selected: _customBudgetMode,
                  onSelected: _isBusinessOpen
                      ? (_) => setState(() {
                            _customBudgetMode = true;
                            _selectedBudget = null;
                          })
                      : null,
                  selectedColor: AppColors.appBar,
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
            if (_customBudgetMode) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _customBudgetCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: tr('product_pricing.custom_amount'),
                  filled: true,
                  fillColor: Colors.grey.shade50,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
            Builder(
              builder: (context) {
                final budget = _resolvedBudgetAmount();
                if (budget == null) {
                  return const SizedBox.shrink();
                }
                final typical = productTypicalUnitPrice(widget.product);
                final estimated = estimateUnitsFromBudget(
                  budget,
                  product: widget.product,
                  typicalUnitPrice: typical,
                );
                final unit = productUnit(widget.product);
                if (estimated == null) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      tr('product_pricing.estimate_unavailable'),
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade600,
                        height: 1.35,
                      ),
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Text(
                      budgetEstimateLabel(
                        budget: budget,
                        estimatedUnits: estimated,
                        unit: unit,
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],

          if (description.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              description,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade600,
                height: 1.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExtrasHeader() {
    final currentTotalExtras = _getTotalExtrasQuantity();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('product_modal.extras_question'),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            tr(
              'product_modal.extras_answer',
              namedArgs: {'currentTotalExtras': currentTotalExtras.toString()},
            ),
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildExtrasList() {
    final extras = _getExtras();

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: extras.length,
      separatorBuilder: (context, index) =>
          Divider(height: 1, indent: 76, color: Colors.grey.shade200),
      itemBuilder: (context, index) {
        final extra = extras[index];
        final extraId = extra['id'].toString();
        final extraName =
            extra['variant_name'] ??
            extra['product_name'] ??
            tr('product_modal.extra');
        final extraPrice = _getItemSellingPrice(
          Map<String, dynamic>.from(extra),
        );
        final extraOriginalPrice = _getItemOriginalPrice(
          Map<String, dynamic>.from(extra),
        );
        final extraImage =
            extra['product_image']?.toString() ??
            extra['image']?.toString() ??
            '';
        final extraQuantity = _selectedExtras[extraId] ?? 0;
        final isSelected = extraQuantity > 0;
        final canIncrease = _canIncreaseExtra(extraId);
        final extraHasOffer =
            _itemHasOffer(Map<String, dynamic>.from(extra)) &&
            extraOriginalPrice > extraPrice;

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: _isBusinessOpen ? () => _toggleExtra(extraId) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.grey.shade100,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: CustomNetworkImage(
                        imageUrl: extraImage,
                        width: 56,
                        height: 56,
                        fit: BoxFit.contain,
                        placeholder: 'restaurant',
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          extraName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: _isBusinessOpen
                                ? Colors.black87
                                : Colors.grey.shade400,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              tr(
                                'product_modal.extra_price',
                                namedArgs: {
                                  'price': extraPrice.toStringAsFixed(2),
                                },
                              ),
                              style: TextStyle(
                                fontSize: 13,
                                color: _isBusinessOpen
                                    ? AppColors.primary
                                    : Colors.grey.shade400,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (extraHasOffer)
                              Text(
                                tr(
                                  'product_modal.extra_price',
                                  namedArgs: {
                                    'price': extraOriginalPrice.toStringAsFixed(
                                      2,
                                    ),
                                  },
                                ),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade500,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                            if (extraHasOffer)
                              _buildExtraOfferChip(
                                Map<String, dynamic>.from(extra),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 8),

                  if (isSelected)
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.grey.shade50,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.grey.shade300),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.remove,
                              size: 16,
                              color: _isBusinessOpen
                                  ? Colors.black87
                                  : Colors.grey.shade400,
                            ),
                            onPressed: _isBusinessOpen
                                ? () => _decreaseExtraQuantity(extraId)
                                : null,
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),

                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              '$extraQuantity',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _isBusinessOpen
                                    ? Colors.black87
                                    : Colors.grey.shade400,
                              ),
                            ),
                          ),

                          IconButton(
                            icon: Icon(
                              Icons.add,
                              size: 16,
                              color: _isBusinessOpen && canIncrease
                                  ? Colors.black87
                                  : Colors.grey.shade400,
                            ),
                            onPressed: _isBusinessOpen && canIncrease
                                ? () => _increaseExtraQuantity(extraId)
                                : null,
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _isBusinessOpen
                              ? Colors.grey.shade400
                              : Colors.grey.shade300,
                          width: 2,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomSection(String buttonText) {
    final budgetReady =
        !_isVariable || (_resolvedBudgetAmount() != null && _resolvedBudgetAmount()! > 0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.08),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            if (!_isVariable)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    productAmountLabel(widget.product),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.remove, size: 20),
                          onPressed: _isBusinessOpen && _quantity > 1
                              ? () => setState(() => _quantity--)
                              : null,
                          color: _isBusinessOpen && _quantity > 1
                              ? Colors.black87
                              : Colors.grey.shade400,
                          padding: const EdgeInsets.all(8),
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            formatProductAmount(_quantity, widget.product),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Colors.black87,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.add, size: 20),
                          onPressed: _isBusinessOpen
                              ? () => setState(() => _quantity++)
                              : null,
                          color: _isBusinessOpen
                              ? Colors.black87
                              : Colors.grey.shade400,
                          padding: const EdgeInsets.all(8),
                          constraints: const BoxConstraints(
                            minWidth: 40,
                            minHeight: 40,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

            if (_isVariable) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  _resolvedBudgetAmount() == null
                      ? variablePriceLabel()
                      : budgetAmountLabel(_resolvedBudgetAmount()!),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),

            SizedBox(
              width: double.infinity,
              height: 54,
              child: _isBusinessOpen
                  ? ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      onPressed: (_isUpdatingCart || !budgetReady)
                          ? null
                          : _updateCart,
                      child: _isUpdatingCart
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            )
                          : Text(
                              _isVariable
                                  ? (_resolvedBudgetAmount() == null
                                      ? buttonText
                                      : '$buttonText · ${budgetAmountLabel(_resolvedBudgetAmount()!)}')
                                  : (_quantity == 0
                                      ? buttonText
                                      : tr(
                                          'product_modal.button_with_total',
                                          namedArgs: {
                                            'action': buttonText,
                                            'quantity': _quantity.toString(),
                                            'total': _getTotalPrice()
                                                .toStringAsFixed(2),
                                          },
                                        )),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    )
                  : Container(
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Text(
                          tr('product_modal.currently_closed'),
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: Colors.grey,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _customBudgetCtrl.dispose();
    _scrollController.dispose();
    _animationController.dispose();
    super.dispose();
  }
}
