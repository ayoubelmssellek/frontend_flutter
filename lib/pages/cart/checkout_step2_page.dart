// lib/pages/cart/checkout_step2_page.dart  
// Step 2: Final Review + Place Order (ALL ORIGINAL LOGIC PRESERVED)

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/models/delivery_driver_model.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/pages/cart/services/cart_service.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/delivery_fees_providers.dart';
import 'package:food_app/services/location_manager.dart';
import 'package:food_app/widgets/checkout/order_confirmation_full_page.dart';
import 'package:food_app/widgets/checkout/order_loading_widget.dart';
import 'package:food_app/widgets/checkout/user_info_widget.dart';
import 'package:easy_localization/easy_localization.dart';

const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class CheckoutStep2Page extends ConsumerStatefulWidget {
  final String selectedDeliveryOption;
  final DeliveryDriver? selectedDeliveryDriver;
  final String notes;

  const CheckoutStep2Page({
    super.key,
    required this.selectedDeliveryOption,
    this.selectedDeliveryDriver,
    required this.notes,
  });

  @override
  ConsumerState<CheckoutStep2Page> createState() => _CheckoutStep2PageState();
}

class _CheckoutStep2PageState extends ConsumerState<CheckoutStep2Page> {
  String _tr(String key, String fallback) {
    try {
      final translation = key.tr();
      return translation == key ? fallback : translation;
    } catch (e) {
      return fallback;
    }
  }

  bool _isSubmittingOrder = false;

  @override
  Widget build(BuildContext context) {
    final cartService = ref.watch(cartServiceProvider);
    final userAsync = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: greyBg,
      appBar: _buildAppBar(),
      body: _buildBody(userAsync, cartService),
      bottomSheet: _buildPlaceOrderButton(cartService, userAsync),
    );
  }

  PreferredSizeWidget _buildAppBar() {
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
              _tr('checkout_page.review_order', 'Review Order'),
              style: const TextStyle(color: black, fontWeight: FontWeight.w700),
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

  Widget _buildBody(AsyncValue<dynamic> userAsync, CartService cartService) {
    return userAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => _buildGuestView(cartService),
      data: (userData) {
        final isLoggedIn = userData['success'] == true;
        if (!isLoggedIn) return _buildGuestView(cartService);

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              UserInfoWidget(userData: userData['data']),
              const SizedBox(height: 16),
              _buildOrderSummary(cartService),
              const SizedBox(height: 100),
            ],
          ),
        );
      },
    );
  }

  Widget _buildOrderSummary(CartService cartService) {
    final feesAsync = ref.watch(deliveryFeesProvider);
    final numberOfShops = cartService.getNumberOfShops();
    final deliveryFee = getDeliveryFee(feesAsync, numberOfShops);
    final serviceFee = getServiceFee(feesAsync);
    final subtotal = cartService.subtotal;
    final total = subtotal + deliveryFee + serviceFee;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _tr('checkout_page.order_summary', 'Order Summary'),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: black,
            ),
          ),
          const SizedBox(height: 16),
          _buildSummaryLine(_tr('checkout_page.subtotal', 'Subtotal'), '${subtotal.toStringAsFixed(2)} MAD'),
          const SizedBox(height: 8),
          _buildSummaryLine(_tr('checkout_page.delivery_fee', 'Delivery'), '${deliveryFee.toStringAsFixed(2)} MAD'),
          const SizedBox(height: 8),
          _buildSummaryLine(_tr('checkout_page.service_fee', 'Service'), '${serviceFee.toStringAsFixed(2)} MAD'),
          const Divider(height: 24),
          _buildSummaryLine(
            _tr('checkout_page.total', 'Total'),
            '${total.toStringAsFixed(2)} MAD',
            isTotal: true,
          ),
          if (widget.notes.isNotEmpty) ...[
            const Divider(height: 24),
            Text(
              _tr('checkout_page.notes', 'Notes'),
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            const SizedBox(height: 4),
            Text(widget.notes, style: TextStyle(color: greyText, fontSize: 13)),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryLine(String label, String value, {bool isTotal = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isTotal ? 16 : 14,
            fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
            color: isTotal ? black : greyText,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isTotal ? 18 : 14,
            fontWeight: FontWeight.w700,
            color: isTotal ? secondaryRed : black,
          ),
        ),
      ],
    );
  }

  Widget _buildGuestView(CartService cartService) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock, size: 80, color: secondaryRed),
            const SizedBox(height: 24),
            Text(
              _tr('checkout_page.login_required', 'Login Required'),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Text(
              _tr('checkout_page.login_required_message', 'You need to login to place orders.'),
              style: TextStyle(fontSize: 15, color: greyText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
              ).then((_) => ref.refresh(currentUserProvider)),
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 16),
              ),
              child: Text(_tr('checkout_page.login_now', 'Login Now')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlaceOrderButton(CartService cartService, AsyncValue<dynamic> userAsync) {
    final feesAsync = ref.watch(deliveryFeesProvider);
    final numberOfShops = cartService.getNumberOfShops();
    final deliveryFee = getDeliveryFee(feesAsync, numberOfShops);
    final serviceFee = getServiceFee(feesAsync);
    final total = cartService.subtotal + deliveryFee + serviceFee;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.1),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: userAsync.maybeWhen(
          data: (userData) {
            final isLoggedIn = userData['success'] == true;
            if (!isLoggedIn) return const SizedBox.shrink();

            return ElevatedButton(
              onPressed: _isSubmittingOrder ? null : () => _processOrder(),
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                minimumSize: const Size(double.infinity, 56),
              ),
              child: _isSubmittingOrder
                  ? const CircularProgressIndicator(color: white)
                  : Text(
                      _tr('checkout_page.place_order', 'Place Order'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: white,
                      ),
                    ),
            );
          },
          orElse: () => const SizedBox.shrink(),
        ),
      ),
    );
  }

  // ✅ ALL ORIGINAL ORDER PROCESSING LOGIC PRESERVED
  Future<void> _processOrder() async {
    final cartService = ref.read(cartServiceProvider);
    final userAsync = ref.read(currentUserProvider);

    if (kDebugMode) {
      cartService.debugCartContents();
    }

    final userData = userAsync.value;
    if (userData == null || userData['success'] != true) {
      _showLoginRequiredDialog();
      return;
    }

    final user = userData['data'];
    final clientId = user['client_id'];

    if (clientId == null || clientId == 0) {
      MessageHandler.showMessage(context, 'checkout_page.invalid_user_account_message');
      return;
    }

    final storedLocation = await LocationManager().getStoredLocation();
    if (storedLocation == null) {
      MessageHandler.showMessage(context, 'checkout_page.location_not_set_message');
      return;
    }

    final locationForOrder = await LocationManager().getLocationForOrder();
    if (locationForOrder == null) {
      MessageHandler.showMessage(context, 'checkout_page.location_expired_message');
      return;
    }

    final street = locationForOrder.street;
    final city = locationForOrder.city;

    if (street.isEmpty || city.isEmpty) {
      MessageHandler.showMessage(context, 'checkout_page.location_not_set_message');
      return;
    }

    if (widget.selectedDeliveryOption == 'choose' && widget.selectedDeliveryDriver == null) {
      MessageHandler.showMessage(context, 'checkout_page.please_select_a_delivery_driver');
      return;
    }

    setState(() => _isSubmittingOrder = true);

    try {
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

      final orderData = await _buildOrderData(user, cartService);
      final orderResult = await ref.read(createOrderProvider(orderData).future);

      if (orderResult['success'] == true) {
        await cartService.clearCart();
        final apiResponse = orderResult['data'] ?? orderResult;
        Navigator.of(context).pop();
        _showOrderConfirmation(apiResponse, cartService.subtotal);
      } else {
        Navigator.of(context).pop();
        MessageHandler.showMessageFromResponse(context, orderResult);
      }
    } catch (e) {
      if (Navigator.of(context).canPop()) Navigator.of(context).pop();

      if (e is DioException) {
        MessageHandler.showMessage(context, ErrorMapper.handleDioError(e));
      } else {
        MessageHandler.showMessage(context, ErrorMapper.handleGenericError(e));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmittingOrder = false);
      }
    }
  }

  Future<Map<String, dynamic>> _buildOrderData(
    Map<String, dynamic> user,
    CartService cartService,
  ) async {
    final location = await LocationManager().getStoredLocation();

    String? fullAddress;
    if (location != null &&
        (location.city?.isNotEmpty == true || location.street?.isNotEmpty == true)) {
      final street = location.street?.isNotEmpty == true ? location.street : '';
      final city = location.city?.isNotEmpty == true ? location.city : '';

      if (street.isNotEmpty && city.isNotEmpty) {
        fullAddress = '$street, $city';
      } else if (street.isNotEmpty) {
        fullAddress = street;
      } else if (city.isNotEmpty) {
        fullAddress = city;
      }
    }

    final deliveryDriverId = widget.selectedDeliveryOption == 'choose' &&
            widget.selectedDeliveryDriver != null
        ? widget.selectedDeliveryDriver!.id
        : null;

    final orderFormat = cartService.toOrderFormat();

    return {
      "client_id": user['client_id'],
      "delivery_driver_id": deliveryDriverId,
      "address": fullAddress,
      "products": orderFormat['products'],
      if (widget.notes.isNotEmpty) "notes": widget.notes,
    };
  }

  void _showOrderConfirmation(Map<String, dynamic> orderResponse, double cartSubtotal) {
    final orderData = orderResponse['order'] ?? orderResponse;
    final totalPrice =
        orderData['total_price']?.toDouble() ?? (cartSubtotal + 2.99 + 1.50);
    final realItemCount = orderData['item_count'] ?? (orderData['items'] as List?)?.length ?? 0;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (context) => OrderConfirmationFullPage(
          orderData: orderData,
          deliveryOption: widget.selectedDeliveryOption,
          selectedDeliveryMan: widget.selectedDeliveryDriver?.name,
          total: totalPrice,
          itemCount: realItemCount,
          notes: widget.notes.isNotEmpty ? widget.notes : null,
        ),
      ),
      (route) => false,
    );
  }

  void _showLoginRequiredDialog() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(_tr('checkout_page.login_required', 'Login Required')),
        content: Text(_tr(
            'checkout_page.login_required_message', 'You need to login to place orders.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_tr('checkout_page.cancel', 'Cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const LoginPage()));
            },
            child: Text(_tr('checkout_page.login_now', 'Login Now')),
          ),
        ],
      ),
    );
  }
}