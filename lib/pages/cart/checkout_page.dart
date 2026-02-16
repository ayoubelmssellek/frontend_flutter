// lib/pages/cart/checkout_page.dart
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/models/delivery_driver_model.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/pages/cart/services/cart_service.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/home/profile_page/client_profile_page.dart';
import 'package:food_app/pages/home/search_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/delivery_fees_providers.dart'; // ✅ NEW: Import delivery fees provider
import 'package:food_app/services/location_manager.dart';
import 'package:food_app/widgets/checkout/cart_items_widget.dart';
import 'package:food_app/widgets/checkout/order_summary_widget.dart';
import 'package:food_app/widgets/checkout/user_info_widget.dart';
import 'package:food_app/widgets/checkout/guest_warning_widget.dart';
import 'package:food_app/widgets/checkout/order_processing_widget.dart';
import 'package:food_app/widgets/checkout/order_confirmation_full_page.dart';
import 'package:food_app/widgets/checkout/delivery_man_selection_widget.dart';
import 'package:food_app/widgets/checkout/order_loading_widget.dart';
import 'package:easy_localization/easy_localization.dart';

// Color Palette from Home Page
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class CheckoutPage extends ConsumerStatefulWidget {
  const CheckoutPage({super.key});

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  String _tr(String key, String fallback) {
    try {
      final translation = key.tr();
      return translation == key ? fallback : translation;
    } catch (e) {
      return fallback;
    }
  }
  bool _isSubmittingOrder = false;
  String _selectedDeliveryOption = 'all';
  DeliveryDriver? _selectedDeliveryDriver;
  bool _isInitializing = true;
  
  final TextEditingController _notesController = TextEditingController();
  final FocusNode _notesFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _initializeCart();
  }

  @override
  void dispose() {
    _notesController.dispose();
    _notesFocusNode.dispose();
    super.dispose();
  }

  Future<void> _initializeCart() async {
    try {
      final cartService = ref.read(cartServiceProvider);
      await cartService.initializeCart();
      
      if (kDebugMode) {
        cartService.debugCartContents();
      }
    } catch (e) {
    } finally {
      if (mounted) {
        setState(() {
          _isInitializing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cartService = ref.watch(cartServiceProvider);
    final userAsync = ref.watch(currentUserProvider);

    return Scaffold(
      backgroundColor: greyBg,
      appBar: PreferredSize(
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
    _tr('checkout_page.checkout', 'Checkout'),
    style: const TextStyle(
      color: white,
      fontWeight: FontWeight.w700,
    ),
  ),
  
  // ✅ Ramadan image background
  flexibleSpace: Stack(
    fit: StackFit.expand,
    children: [
      // Gradient (fallback)
      Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [primaryYellow, accentYellow],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
      ),
      
      // Ramadan image
      Image.asset(
        'assets/images/ramadandeign.png',
        fit: BoxFit.cover,
        alignment: Alignment.topCenter,
        errorBuilder: (context, error, stackTrace) {
          return const SizedBox.shrink();
        },
      ),
    ],
  ),
  
  elevation: 0,
  centerTitle: true,
  iconTheme: const IconThemeData(color: white),
),
          ),
        ),
      ),
      body: _buildBody(userAsync, cartService),
      bottomSheet: _buildBottomSheet(cartService, userAsync),
      bottomNavigationBar: _buildBottomNavigationBar(2),
    );
  }

Widget _buildBottomNavigationBar(int currentIndex) {
  return Container(
    decoration: BoxDecoration(
      boxShadow: [
        BoxShadow(
          color: black.withOpacity(0.08),
          blurRadius: 20,
          offset: const Offset(0, -2),
        ),
      ],
    ),
    child: Stack(
      children: [
        // 🔹 Background Image
        Positioned.fill(
          child: Image.asset(
            'assets/images/ramadandeign.png',
            fit: BoxFit.cover,
            alignment: Alignment.center,
            errorBuilder: (context, error, stackTrace) {
              // Fallback to gradient if image not found
              return Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Color(0xFFCFC000),
                      Color(0xFFFFD600),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
              );
            },
          ),
        ),
        
        // 🔹 Semi-transparent dark overlay (optional - for better contrast)
        Positioned.fill(
          child: Container(
            color: Colors.black.withOpacity(0.2), // Adjust or remove if too dark
          ),
        ),
        
        // 🔹 Original BottomNavigationBar with WHITE icons/text
        BottomNavigationBar(
          currentIndex: currentIndex,
          onTap: (index) {
            if (index == 0) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const ClientHomePage()),
              );
            } else if (index == 1) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const SearchPage()),
              );
            } else if (index == 2) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const CheckoutPage()),
              );
            } else if (index == 3) {
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const ProfilePage()),
              );
            }
          },
          type: BottomNavigationBarType.fixed,
          backgroundColor: Colors.transparent, // 🔹 Transparent to show background
          elevation: 0, // 🔹 Remove default elevation
          selectedItemColor: white, // 🔹 Changed to white
          unselectedItemColor: white.withOpacity(0.7), // 🔹 Changed to white with opacity
          selectedLabelStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 11,
            color: white, // 🔹 White text
          ),
          unselectedLabelStyle: TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 11,
            color: white.withOpacity(0.7), // 🔹 White text with opacity
          ),
          items: [
            BottomNavigationBarItem(
              icon: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                decoration: BoxDecoration(
                  color: currentIndex == 0 
                      ? white.withOpacity(0.2) // 🔹 White semi-transparent background
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.home_rounded,
                  size: 22,
                  color: white, // 🔹 White icon
                ),
              ),
              label: _tr('checkout_page.home', 'Home'),
            ),
            BottomNavigationBarItem(
              icon: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                decoration: BoxDecoration(
                  color: currentIndex == 1 
                      ? white.withOpacity(0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.search_rounded,
                  size: 22,
                  color: white,
                ),
              ),
              label: _tr('checkout_page.search', 'Search'),
            ),
            BottomNavigationBarItem(
              icon: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                decoration: BoxDecoration(
                  color: currentIndex == 2 
                      ? white.withOpacity(0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.shopping_cart_rounded,
                  size: 22,
                  color: white,
                ),
              ),
              label: _tr('checkout_page.cart', 'Cart'),
            ),
            BottomNavigationBarItem(
              icon: Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                decoration: BoxDecoration(
                  color: currentIndex == 3 
                      ? white.withOpacity(0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.person_rounded,
                  size: 22,
                  color: white,
                ),
              ),
              label: _tr('checkout_page.profile', 'Profile'),
            ),
          ],
        ),
      ],
    ),
  );
}
  Widget _buildBody(AsyncValue<dynamic> userAsync, CartService cartService) {
    if (_isInitializing) {
      return _buildCartSkeletonLoading();
    }

    if (cartService.isEmpty) {
      return Center(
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
              _tr('checkout_page.cart_empty', 'Your cart is empty'),
              style: const TextStyle(
                fontSize: 20,
                color: black,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                _tr('checkout_page.add_items_message', 'Add some items to continue'),
                style: const TextStyle(
                  fontSize: 15,
                  color: greyText,
                ),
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
              label: Text(_tr('checkout_page.add_items', 'Browse Menu')),
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                foregroundColor: white,
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 2,
              ),
            ),
          ],
        ),
      );
    }

    return userAsync.when(
      loading: () => _buildUserInfoSkeletonLoading(),
      error: (error, stack) => Column(
        children: [
          const GuestWarningWidget(),
          Expanded(child: CartItemsWidget()),
        ],
      ),
      data: (userData) {
        final isLoggedIn = userData['success'] == true;
        
        final double subtotal = cartService.subtotal;
        
        // ✅ UPDATED: Get fees from API provider
        final feesAsync = ref.watch(deliveryFeesProvider);
        final int numberOfShops = cartService.getNumberOfShops();
        final double deliveryFee = getDeliveryFee(feesAsync, numberOfShops);
        final double serviceFee = getServiceFee(feesAsync);

        
        return Column(
          children: [
            if (!isLoggedIn) const GuestWarningWidget(),
            if (isLoggedIn) UserInfoWidget(userData: userData['data']),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const CartItemsWidget(),
                    const SizedBox(height: 16),
                    _buildNotesSection(),
                    const SizedBox(height: 16),
                    OrderSummaryWidget(
                      subtotal: subtotal,
                      deliveryFee: deliveryFee,
                      serviceFee: serviceFee,
                      selectedDeliveryOption: _selectedDeliveryOption,
                      selectedDeliveryMan: _selectedDeliveryDriver?.name,
                      onDeliveryOptionChanged: (option) {
                        setState(() => _selectedDeliveryOption = option);
                      },
                      onSelectDeliveryMan: () => _selectDeliveryMan(),
                    ),
                    const SizedBox(height: 120),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildNotesSection() {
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: primaryYellow.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.edit_note_rounded,
                  color: primaryYellow,
                  size: 18,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _tr('checkout_page.additional_notes', 'Additional Notes'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: black,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _tr('checkout_page.optional', '(Optional)'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: greyText,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesController,
            focusNode: _notesFocusNode,
            maxLines: 3,
            maxLength: 200,
            decoration: InputDecoration(
              hintText: _tr(
                'checkout_page.notes_hint',
                'Add special instructions for your order (e.g., door code, allergies, preferences)',
              ),
              hintStyle: TextStyle(
                color: greyText.withOpacity(0.7),
                fontSize: 13,
              ),
              filled: true,
              fillColor: greyBg,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: lightGrey),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: lightGrey),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: primaryYellow, width: 2),
              ),
              contentPadding: const EdgeInsets.all(12),
              counterStyle: TextStyle(
                fontSize: 11,
                color: greyText,
              ),
            ),
            style: const TextStyle(
              fontSize: 14,
              color: black,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.info_outline, size: 14, color: greyText),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _tr(
                    'checkout_page.notes_info',
                    'Your notes will be shared with the store and delivery partner',
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    color: greyText,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCartSkeletonLoading() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildCartItemSkeleton(),
          const SizedBox(height: 16),
          _buildCartItemSkeleton(),
          const SizedBox(height: 16),
          _buildCartItemSkeleton(),
          const SizedBox(height: 24),
          _buildOrderSummarySkeleton(),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildCartItemSkeleton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 120,
                  height: 16,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  height: 12,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 180,
                  height: 12,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      width: 60,
                      height: 16,
                      decoration: BoxDecoration(
                        color: lightGrey,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    Container(
                      width: 80,
                      height: 32,
                      decoration: BoxDecoration(
                        color: lightGrey,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderSummarySkeleton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 120,
            height: 20,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 16),
          _buildSummaryLineSkeleton(),
          const SizedBox(height: 12),
          _buildSummaryLineSkeleton(),
          const SizedBox(height: 12),
          _buildSummaryLineSkeleton(),
          const SizedBox(height: 16),
          Container(
            height: 1,
            color: lightGrey,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 60,
                height: 20,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              Container(
                width: 80,
                height: 20,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryLineSkeleton() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          width: 100,
          height: 14,
          decoration: BoxDecoration(
            color: lightGrey,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        Container(
          width: 60,
          height: 14,
          decoration: BoxDecoration(
            color: lightGrey,
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ],
    );
  }

  Widget _buildUserInfoSkeletonLoading() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          _buildUserInfoSkeleton(),
          const SizedBox(height: 16),
          _buildCartItemSkeleton(),
          const SizedBox(height: 16),
          _buildCartItemSkeleton(),
          const SizedBox(height: 24),
          _buildOrderSummarySkeleton(),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildUserInfoSkeleton() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: lightGrey,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 120,
                  height: 16,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 100,
                  height: 14,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  height: 12,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSheet(CartService cartService, AsyncValue<dynamic> userAsync) {
    if (cartService.isEmpty) return const SizedBox.shrink();

    final double subtotal = cartService.subtotal;
    
    // ✅ UPDATED: Get fees from API provider
    final feesAsync = ref.watch(deliveryFeesProvider);
    final int numberOfShops = cartService.getNumberOfShops();
    final double deliveryFee = getDeliveryFee(feesAsync, numberOfShops);
    final double serviceFee = getServiceFee(feesAsync);
    
    final double total = subtotal + deliveryFee + serviceFee;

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
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(20),
          topRight: Radius.circular(20),
        ),
      ),
      child: SafeArea(
        child: userAsync.when(
          loading: () => _buildBottomSheetSkeleton(),
          error: (error, stack) => _buildGuestOrderWidget(total),
          data: (userData) {
            final isLoggedIn = userData['success'] == true;
            
            return isLoggedIn
                ? OrderProcessingWidget(
                    isSubmitting: _isSubmittingOrder,
                    total: total,
                    onProcessOrder: _processOrder,
                  )
                : _buildGuestOrderWidget(total);
          },
        ),
      ),
    );
  }

  Widget _buildBottomSheetSkeleton() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 60,
                  height: 14,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: 100,
                  height: 20,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 120,
            height: 48,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGuestOrderWidget(double total) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                secondaryRed.withOpacity(0.1),
                secondaryRed.withOpacity(0.05),
              ],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: secondaryRed.withOpacity(0.2),
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.info_outline, color: secondaryRed, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _tr('checkout_page.login_to_place_order', 'Login to place order'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: black,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr('checkout_page.total', 'Total'),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: greyText,
                  ),
                ),
                const SizedBox(height: 2),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [secondaryRed, Color(0xFFE04B4B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: secondaryRed.withOpacity(0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Text(
                    '${total.toStringAsFixed(2)} MAD',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                ).then((_) {
                  ref.refresh(currentUserProvider);
                }),
                icon: const Icon(Icons.login, size: 18),
                label: Text(
                  _tr('checkout_page.login_now', 'Login Now'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: secondaryRed,
                  foregroundColor: white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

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
      MessageHandler.showMessage(
        context,
        'checkout_page.invalid_user_account_message'
      );
      return;
    }

    final storedLocation = await LocationManager().getStoredLocation();
    if (storedLocation == null) {
      MessageHandler.showMessage(
        context,
        'checkout_page.location_not_set_message'
      );
      return;
    }

    final locationForOrder = await LocationManager().getLocationForOrder();
    if (locationForOrder == null) {
      MessageHandler.showMessage(
        context,
        'checkout_page.location_expired_message'
      );
      return;
    }

    final street = locationForOrder.street;
    final city = locationForOrder.city;

    if (street.isEmpty || city.isEmpty) {
      MessageHandler.showMessage(
        context,
        'checkout_page.location_not_set_message'
      );
      return;
    }

    if (_selectedDeliveryOption == 'choose' && _selectedDeliveryDriver == null) {
      MessageHandler.showMessage(
        context,
        'checkout_page.please_select_a_delivery_driver'
      );
      return;
    }

    setState(() => _isSubmittingOrder = true);

    try {
      Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => const OrderLoadingWidget(
            duration: Duration(seconds: 3),
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: animation,
              child: child,
            );
          },
        ),
      );

      await Future.delayed(const Duration(seconds: 3));

      final orderData = await _buildOrderData(user, cartService);
  

      final orderResult = await ref.read(createOrderProvider(orderData).future);

      if (orderResult['success'] == true) {
        await cartService.clearCart();
        
        _notesController.clear();
        
        final apiResponse = orderResult['data'] ?? orderResult;
        
        Navigator.of(context).pop();
        
        _showOrderConfirmation(apiResponse, cartService.subtotal);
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
    CartService cartService,
  ) async {
    final location = await LocationManager().getStoredLocation();
    
    String? fullAddress;
    if (location != null && (location.city?.isNotEmpty == true || location.street?.isNotEmpty == true)) {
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

    final deliveryDriverId = _selectedDeliveryOption == 'choose' && _selectedDeliveryDriver != null 
        ? _selectedDeliveryDriver!.id 
        : null;

    final orderFormat = cartService.toOrderFormat();
    
    final notes = _notesController.text.trim();
    
    return {
      "client_id": user['client_id'],
      "delivery_driver_id": deliveryDriverId,
      "address": fullAddress,
      "products": orderFormat['products'],
      if (notes.isNotEmpty) "notes": notes,
    };
  }

  void _showLoginRequiredDialog() {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: secondaryRed.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.lock,
                  size: 30,
                  color: secondaryRed,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                _tr('checkout_page.login_required', 'Login Required'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: black,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _tr('checkout_page.login_required_message', 'You need to login to place orders.'),
                style: const TextStyle(
                  fontSize: 14,
                  color: greyText,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: lightGrey),
                        backgroundColor: white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        _tr('checkout_page.cancel', 'Cancel'),
                        style: const TextStyle(
                          color: black,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginPage()))
                          .then((_) {
                            ref.refresh(currentUserProvider);
                          });
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: secondaryRed,
                        foregroundColor: white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        _tr('checkout_page.login_now', 'Login Now'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showOrderConfirmation(Map<String, dynamic> orderResponse, double cartSubtotal) {
    final cartService = ref.read(cartServiceProvider);
    
    final orderData = orderResponse['order'] ?? orderResponse;
    final orderId = orderData['id']?.toString() ?? 'N/A';
    
    final double totalPrice = orderData['total_price']?.toDouble() ?? (cartSubtotal + 2.99 + 1.50);
    
    final address = orderData['address'] ?? 'User Address';
    final status = orderData['status'] ?? _tr('checkout_page.pending','pending');
    final clientId = orderData['client_id']?.toString() ?? 'N/A';
    final deliveryDriverId = orderData['delivery_driver_id']?.toString() ?? _tr('checkout_page.not_assigned','Not assigned');
    final items = orderData['items'] as List<dynamic>? ?? [];
    final realItemCount = orderData['item_count'] ?? items.length;
    
    final notes = orderData['notes']?.toString();
    
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => OrderConfirmationFullPage(
          orderData: orderData,
          deliveryOption: _selectedDeliveryOption,
          selectedDeliveryMan: _selectedDeliveryDriver?.name,
          total: totalPrice,
          itemCount: realItemCount,
          notes: notes,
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
}