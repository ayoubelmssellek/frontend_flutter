// lib/pages/checkout/step2_payment_review_page.dart
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/models/delivery_driver_model.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/delivery_fees_providers.dart' as fees;
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/config/service_areas_config.dart';
import 'package:food_app/widgets/checkout/price_breakdown_card.dart';
import 'package:food_app/widgets/checkout/delivery_man_selection_widget.dart';
import 'package:food_app/widgets/checkout/order_loading_widget.dart';
import 'package:food_app/pages/cart/step3_order_confirmation_page.dart';
import 'package:food_app/widgets/checkout/user_info_card.dart';

// Colors
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class Step2PaymentReviewPage extends ConsumerStatefulWidget {
  final String notes;

  const Step2PaymentReviewPage({super.key, required this.notes});

  @override
  ConsumerState<Step2PaymentReviewPage> createState() =>
      _Step2PaymentReviewPageState();
}

class _Step2PaymentReviewPageState
    extends ConsumerState<Step2PaymentReviewPage> {
  String _selectedDeliveryOption = 'all';
  DeliveryDriver? _selectedDeliveryDriver;
  bool _isSubmittingOrder = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      fees.refreshDeliveryFees(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cartService = ref.watch(cartServiceProvider);

    // ✅ EMPTY CART CHECK
    if (cartService.isEmpty) {
      return _buildEmptyCartPage(context);
    }

    final userAsync = ref.watch(currentUserProvider);
    final double subtotal = cartService.subtotal;
    final feesAsync = ref.watch(fees.deliveryFeesProvider);
    final int numberOfShops = cartService.getNumberOfShops();
    final double deliveryFee = fees.getDeliveryFee(feesAsync, numberOfShops);
    final double serviceFee = fees.getServiceFee(feesAsync);
    final double total = subtotal + deliveryFee + serviceFee;
    final selectedLocation = ref.watch(selectedLocationProvider);

    return Scaffold(
      backgroundColor: greyBg,
      appBar: _buildAppBar(context),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          children: [
            // 1️⃣ User Info
            userAsync.when(
              data: (userData) {
                final isLoggedIn = userData['success'] == true;
                if (!isLoggedIn) return const SizedBox.shrink();
                return UserInfoWidget(
                  userData: userData['data'],
                  margin: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                );
              },
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
            const SizedBox(height: 12),

            // 2️⃣ Price Breakdown with Delivery Options
            PriceBreakdownCard(
              subtotal: subtotal,
              deliveryFee: deliveryFee,
              serviceFee: serviceFee,
              showDeliveryOptions: true,
              selectedDeliveryOption: _selectedDeliveryOption,
              selectedDeliveryMan: _selectedDeliveryDriver?.name,
              onDeliveryOptionChanged: (option) {
                setState(() => _selectedDeliveryOption = option);
              },
              onSelectDeliveryMan: _selectDeliveryMan,
            ),
            const SizedBox(height: 100),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomButton(
        context,
        total,
        userAsync,
        selectedLocation,
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(60),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(30),
            bottomRight: Radius.circular(30),
          ),
          boxShadow: [
            BoxShadow(
              color: black.withOpacity(0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.only(
            bottomLeft: Radius.circular(30),
            bottomRight: Radius.circular(30),
          ),
          child: AppBar(
            title: Text(
              _tr('checkout.review_order', 'مراجعة الطلب'),
              style: const TextStyle(
                color: black,
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            flexibleSpace: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [primaryYellow, accentYellow],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
            elevation: 0,
            centerTitle: true,
            iconTheme: const IconThemeData(color: black),
          ),
        ),
      ),
    );
  }

  // ✅ EMPTY CART PAGE
  Widget _buildEmptyCartPage(BuildContext context) {
    return Scaffold(
      backgroundColor: greyBg,
      appBar: _buildAppBar(context),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: primaryYellow.withOpacity(0.2),
                    blurRadius: 20,
                    spreadRadius: 5,
                  ),
                ],
              ),
              child: Icon(
                Icons.shopping_cart_outlined,
                size: 60,
                color: primaryYellow,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _tr('cart.empty', 'السلة فارغة'),
              style: const TextStyle(
                fontSize: 22,
                color: black,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                _tr('cart.add_items', 'أضف منتجات لتتمكن من الطلب'),
                style: const TextStyle(fontSize: 15, color: greyText),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const ClientHomePage()),
                );
              },
              icon: const Icon(Icons.store, size: 20),
              label: Text(_tr('cart.browse_menu', 'تصفح القائمة')),
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                foregroundColor: white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomButton(
    BuildContext context,
    double total,
    AsyncValue<dynamic> userAsync,
    LocationModel? selectedLocation,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.1),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Place Order Button
            ElevatedButton(
              onPressed: _isSubmittingOrder || selectedLocation == null
                  ? null
                  : _processOrder,
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                foregroundColor: white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                disabledBackgroundColor: greyText.withOpacity(0.3),
              ),
              child: _isSubmittingOrder
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            color: white,
                            strokeWidth: 2,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _tr('checkout.processing', 'جاري المعالجة...'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle_outline, size: 22),
                        const SizedBox(width: 10),
                        Text(
                          _tr('checkout.place_order', 'تأكيد الطلب'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _selectDeliveryMan() {
    showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return DeliveryManSelectionWidget(
          onDeliveryManSelected: (deliveryDriver) {
            setState(() {
              _selectedDeliveryDriver = deliveryDriver;
            });
          },
        );
      },
    );
  }

  Future<void> _processOrder() async {
    final cartService = ref.read(cartServiceProvider);
    final userAsync = ref.read(currentUserProvider);

    // Validation
    final userData = userAsync.value;
    if (userData == null || userData['success'] != true) {
      MessageHandler.showMessage(
        context,
        'checkout_page.login_required_message',
      );
      return;
    }

    final user = userData['data'];
    final clientId = user['client_id'];

    if (clientId == null || clientId == 0) {
      MessageHandler.showMessage(
        context,
        'checkout_page.invalid_user_account_message',
      );
      return;
    }

    // Get location (prefer selected address)
    final locationService = ref.read(locationServiceProvider);
    final selectedLocation = ref.read(selectedLocationProvider);
    final currentLocation = locationService.lastKnownLocation;
    final locationToUse = selectedLocation ?? currentLocation;

    if (locationToUse == null) {
      _showLocationNotSetDialog();
      return;
    }

    // If using live location, ensure it's recent. Saved/selected addresses are allowed.
    if (selectedLocation == null && !locationToUse.isRecent) {
      _showLocationExpiredDialog();
      return;
    }

    final serviceArea = ServiceAreasConfig.checkLocation(locationToUse);
    if (!serviceArea.isAvailable) {
      _showServiceAreaUnavailableDialog(serviceArea);
      return;
    }

    if (_selectedDeliveryOption == 'choose' &&
        _selectedDeliveryDriver == null) {
      MessageHandler.showMessage(
        context,
        'checkout_page.please_select_a_delivery_driver',
      );
      return;
    }

    setState(() => _isSubmittingOrder = true);

    try {
      // Show loading
      Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              const OrderLoadingWidget(duration: Duration(seconds: 3)),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );

      await Future.delayed(const Duration(seconds: 3));

      // Build order data
      final orderData = await _buildOrderData(user, cartService, locationToUse);

      // Submit order
      final orderResult = await ref.read(createOrderProvider(orderData).future);

      if (orderResult['success'] == true) {
        await cartService.clearCart();

        final apiResponse = orderResult['data'] ?? orderResult;
        final totalItems = cartService.totalItems;

        Navigator.of(context).pop(); // Close loading

        // Navigate to confirmation (reuse existing widget)
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => Step3OrderConfirmationPage(
              orderData: apiResponse,
              deliveryOption: _selectedDeliveryOption,
              selectedDeliveryMan: _selectedDeliveryDriver?.name,
              total: cartService.subtotal,
              itemCount: totalItems,
              notes: widget.notes.isNotEmpty ? widget.notes : null,
            ),
          ),
        );
      } else {
        Navigator.of(context).pop();
        MessageHandler.showMessageFromResponse(context, orderResult);
      }
    } catch (e) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      if (e is DioException) {
        final errorKey = ErrorMapper.handleDioError(e);
        MessageHandler.showMessage(context, errorKey);
      } else {
        final errorKey = ErrorMapper.handleGenericError(e);
        MessageHandler.showMessage(context, errorKey);
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmittingOrder = false);
      }
    }
  }

  Future<Map<String, dynamic>> _buildOrderData(
    Map<String, dynamic> user,
    cartService,
    LocationModel location,
  ) async {
    final fullAddress = location.fullAddress.isNotEmpty
        ? location.fullAddress
        : location.address;
    final locationName = location.shortAddress.isNotEmpty
        ? location.shortAddress
        : fullAddress;

    final deliveryDriverId =
        _selectedDeliveryOption == 'choose' && _selectedDeliveryDriver != null
        ? _selectedDeliveryDriver!.id
        : null;

    final orderFormat = cartService.toOrderFormat();
    final addressDetails = await _resolveAddressDetails(location);

    return {
      "client_id": user['client_id'],
      "delivery_driver_id": deliveryDriverId,
      "address": fullAddress,
      "location_name": locationName,
      "latitude": location.latitude,
      "longitude": location.longitude,
      if (addressDetails.floor != null) "floor": addressDetails.floor,
      if (addressDetails.buildingName != null)
        "building_name": addressDetails.buildingName,
      if (addressDetails.locationNotes != null)
        "location_notes": addressDetails.locationNotes,
      "products": orderFormat['products'],
      if (widget.notes.isNotEmpty) "notes": widget.notes,
    };
  }

  Future<_AddressDetailsPayload> _resolveAddressDetails(
    LocationModel location,
  ) async {
    try {
      final savedAddresses = await ref.read(savedAddressesProvider.future);
      SavedAddressModel? matched;

      for (final addr in savedAddresses) {
        if (addr.location.latitude == location.latitude &&
            addr.location.longitude == location.longitude) {
          matched = addr;
          break;
        }
      }

      if (matched == null) {
        return const _AddressDetailsPayload();
      }

      return _AddressDetailsPayload(
        floor: _cleanNullable(matched.apartmentFloor),
        buildingName: _cleanNullable(matched.buildingName),
        locationNotes: _cleanNullable(matched.additionalNotes),
      );
    } catch (_) {
      return const _AddressDetailsPayload();
    }
  }

  String? _cleanNullable(String? value) {
    if (value == null) return null;
    final cleaned = value.trim();
    return cleaned.isEmpty ? null : cleaned;
  }

  void _showLocationNotSetDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_tr('checkout_page.location_not_set', 'الموقع غير محدد')),
        content: Text(
          _tr('checkout_page.please_set_location', 'يرجى تحديد موقعك'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.ok', 'حسناً')),
          ),
        ],
      ),
    );
  }

  void _showLocationExpiredDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_tr('checkout_page.location_expired', 'الموقع منتهي')),
        content: Text(
          _tr('checkout_page.please_refresh_location', 'يرجى تحديث الموقع'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.ok', 'حسناً')),
          ),
        ],
      ),
    );
  }

  void _showServiceAreaUnavailableDialog(ServiceAreaResult serviceArea) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          _tr('checkout_page.service_unavailable', 'الخدمة غير متوفرة'),
        ),
        content: Text(
          _tr('checkout_page.not_available_in_area', 'غير متوفر في منطقتك'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('common.ok', 'حسناً')),
          ),
        ],
      ),
    );
  }
}

class _AddressDetailsPayload {
  final String? floor;
  final String? buildingName;
  final String? locationNotes;

  const _AddressDetailsPayload({
    this.floor,
    this.buildingName,
    this.locationNotes,
  });
}
