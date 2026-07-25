// lib/pages/checkout/step1_delivery_details_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/pages/cart/step2_payment_review_page.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/service_requests/create_service_request_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/providers/delivery_fees_providers.dart';
import 'package:food_app/widgets/checkout/order_notes_card.dart';
import 'package:food_app/widgets/checkout/cart_items_widget.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/theme/app_colors.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class Step1DeliveryDetailsPage extends ConsumerStatefulWidget {
  const Step1DeliveryDetailsPage({super.key});

  @override
  ConsumerState<Step1DeliveryDetailsPage> createState() =>
      _Step1DeliveryDetailsPageState();
}

class _Step1DeliveryDetailsPageState
    extends ConsumerState<Step1DeliveryDetailsPage> {
  final TextEditingController _notesController = TextEditingController();
  final FocusNode _notesFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    // Prefetch fee rates as soon as checkout opens (Redis→DB on server).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(deliveryFeesProvider);
      final cart = ref.read(cartServiceProvider);
      if (cart.hasOnlyVariablePriceItems && mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute<void>(
            builder: (_) => CreateServiceRequestPage(
              weighableCartItems: cart.variablePriceItems,
            ),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _notesController.dispose();
    _notesFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep fee rates warm while on checkout step 1.
    ref.watch(deliveryFeesProvider);

    final cartService = ref.watch(cartServiceProvider);
    final loggedIn = ref.watch(authStateProvider);

    // ✅ EMPTY CART CHECK
    if (cartService.isEmpty) {
      return _buildEmptyCartPage(context);
    }

    // authState is the source of truth — don't block checkout on profile fetch.
    final showGuest = !loggedIn;

    return Scaffold(
      backgroundColor: greyBg,
      appBar: _buildAppBar(context),
      body: showGuest
          ? _buildGuestView(context)
          : _buildAuthenticatedView(context),
      bottomNavigationBar: _buildBottomButton(context, showGuest: showGuest),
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
              _tr('checkout.title', 'إتمام الطلب'),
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

  Widget _buildGuestView(BuildContext context) {
    return Column(
      children: [
        // Show cart items even for guests
        const Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: CartItemsWidget(),
          ),
        ),
      ],
    );
  }

  Widget _buildAuthenticatedView(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CartItemsWidget(),
          const SizedBox(height: 12),
          OrderNotesCard(
            controller: _notesController,
            focusNode: _notesFocusNode,
            collapsible: true,
          ),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget? _buildBottomButton(
    BuildContext context, {
    required bool showGuest,
  }) {
    final cartService = ref.watch(cartServiceProvider);

    // ✅ Don't show button if cart is empty
    if (cartService.isEmpty) return null;

    if (showGuest) {
      return _buildGuestBottomButton(context);
    }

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
        child: ElevatedButton(
          onPressed: () => _continueToPayment(context),
          style: ElevatedButton.styleFrom(
            backgroundColor: secondaryRed,
            foregroundColor: white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                _tr('checkout.continue', 'المتابعة'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.arrow_forward, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGuestBottomButton(BuildContext context) {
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
        child: ElevatedButton.icon(
          onPressed: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const LoginPage()),
            ).then((_) => ref.refresh(currentUserProvider));
          },
          icon: const Icon(Icons.login, size: 20),
          label: Text(
            _tr('checkout.login_to_order', 'تسجيل الدخول للطلب'),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: secondaryRed,
            foregroundColor: white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ),
    );
  }

  void _continueToPayment(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Step2PaymentReviewPage(
          notes: _notesController.text.trim(),
        ),
      ),
    );
  }
}
