// lib/pages/checkout/step1_delivery_details_page.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/pages/cart/step2_payment_review_page.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/providers/delivery_fees_providers.dart' as fees;
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/widgets/checkout/order_notes_card.dart';
import 'package:food_app/widgets/checkout/cart_items_widget.dart';
import 'package:food_app/pages/auth/login_page.dart';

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
  bool _isSummaryExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      fees.refreshDeliveryFees(ref);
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
    final userAsync = ref.watch(currentUserProvider);
    final cartService = ref.watch(cartServiceProvider);
    final selectedLocation = ref.watch(selectedLocationProvider);
    final feesAsync = ref.watch(fees.deliveryFeesProvider);
    final int numberOfShops = cartService.getNumberOfShops();
    final double subtotal = cartService.subtotal;
    final double deliveryFee = fees.getDeliveryFee(feesAsync, numberOfShops);
    final double serviceFee = fees.getServiceFee(feesAsync);
    final double total = subtotal + deliveryFee + serviceFee;

    // ✅ EMPTY CART CHECK
    if (cartService.isEmpty) {
      return _buildEmptyCartPage(context);
    }

    return Scaffold(
      backgroundColor: greyBg,
      appBar: _buildAppBar(context),
      body: userAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => _buildGuestView(context),
        data: (userData) {
          final isLoggedIn = userData['success'] == true;

          if (!isLoggedIn) {
            return _buildGuestView(context);
          }

          return _buildAuthenticatedView(
            context,
            userData['data'],
            selectedLocation,
          );
        },
      ),
      bottomNavigationBar: _buildBottomButton(
        context,
        userAsync,
        selectedLocation,
        subtotal,
        deliveryFee,
        serviceFee,
        total,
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

  // ✅ BETTER ORDER: User Info → Cart Items → Notes
  Widget _buildAuthenticatedView(
    BuildContext context,
    Map<String, dynamic> userData,
    LocationModel? selectedLocation,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        children: [
          // 1️⃣ Cart Items (MOST IMPORTANT - What they're ordering)
          const CartItemsWidget(),
          const SizedBox(height: 12),

          // 2️⃣ Order Notes (Optional)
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
    BuildContext context,
    AsyncValue<dynamic> userAsync,
    LocationModel? selectedLocation,
    double subtotal,
    double deliveryFee,
    double serviceFee,
    double total,
  ) {
    final cartService = ref.watch(cartServiceProvider);

    // ✅ Don't show button if cart is empty
    if (cartService.isEmpty) return null;

    return userAsync.when(
      loading: () => null,
      error: (_, __) => _buildGuestBottomButton(
        context,
        subtotal,
        deliveryFee,
        serviceFee,
        total,
      ),
      data: (userData) {
        final isLoggedIn = userData['success'] == true;

        if (!isLoggedIn) {
          return _buildGuestBottomButton(
            context,
            subtotal,
            deliveryFee,
            serviceFee,
            total,
          );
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildOrderSummary(
                  subtotal: subtotal,
                  deliveryFee: deliveryFee,
                  serviceFee: serviceFee,
                  total: total,
                ),
                const SizedBox(height: 10),
                ElevatedButton(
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
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildGuestBottomButton(
    BuildContext context,
    double subtotal,
    double deliveryFee,
    double serviceFee,
    double total,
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
            _buildOrderSummary(
              subtotal: subtotal,
              deliveryFee: deliveryFee,
              serviceFee: serviceFee,
              total: total,
            ),
            const SizedBox(height: 10),
            ElevatedButton.icon(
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
          ],
        ),
      ),
    );
  }

  Widget _buildOrderSummary({
    required double subtotal,
    required double deliveryFee,
    required double serviceFee,
    required double total,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: lightGrey),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () {
              setState(() => _isSummaryExpanded = !_isSummaryExpanded);
            },
            borderRadius: BorderRadius.circular(10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: secondaryRed.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.receipt_long,
                    color: secondaryRed,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _tr('checkout.order_summary', 'ملخص الطلب'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: black,
                    ),
                  ),
                ),
                Text(
                  '${total.toStringAsFixed(2)} ${'common.currency'.tr()}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: secondaryRed,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  _isSummaryExpanded ? Icons.expand_less : Icons.expand_more,
                  color: greyText,
                ),
              ],
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Column(
              children: [
                const SizedBox(height: 12),
                _buildSummaryRow(
                  _tr('price_breakdown.subtotal', 'المجموع الفرعي'),
                  subtotal,
                ),
                const SizedBox(height: 6),
                _buildSummaryRow(
                  _tr('price_breakdown.delivery_fee', 'رسوم التوصيل'),
                  deliveryFee,
                ),
                const SizedBox(height: 6),
                _buildSummaryRow(
                  _tr('price_breakdown.service_fee', 'رسوم الخدمة'),
                  serviceFee,
                ),
                const SizedBox(height: 8),
                Divider(height: 1, color: lightGrey),
                const SizedBox(height: 8),
                _buildSummaryRow(
                  _tr('price_breakdown.total', 'المجموع الكلي'),
                  total,
                  isTotal: true,
                ),
              ],
            ),
            crossFadeState: _isSummaryExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, double amount, {bool isTotal = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w500,
            color: isTotal ? black : greyText,
          ),
        ),
        Text(
          '${amount.toStringAsFixed(2)} ${'common.currency'.tr()}',
          style: TextStyle(
            fontSize: 13,
            fontWeight: isTotal ? FontWeight.bold : FontWeight.w600,
            color: isTotal ? secondaryRed : black,
          ),
        ),
      ],
    );
  }

  void _continueToPayment(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            Step2PaymentReviewPage(notes: _notesController.text.trim()),
      ),
    );
  }
}
