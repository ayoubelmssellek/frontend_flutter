// lib/pages/checkout/step2_payment_review_page.dart
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/models/delivery_driver_model.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/delivery_fees_providers.dart' as fees;
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/config/service_areas_config.dart';
import 'package:food_app/widgets/checkout/price_breakdown_card.dart';
import 'package:food_app/widgets/checkout/delivery_man_selection_widget.dart';
import 'package:food_app/widgets/checkout/order_loading_widget.dart';
import 'package:food_app/widgets/checkout/order_notes_card.dart';
import 'package:food_app/pages/cart/step3_order_confirmation_page.dart';
import 'package:food_app/widgets/checkout/user_info_card.dart';
import 'package:food_app/widgets/location/google_maps_picker.dart';
import 'package:food_app/services/location/address_selection_sheet.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/promo_pricing.dart';
import 'package:food_app/services/analytics_service.dart';
import 'package:food_app/services/feature_flags_service.dart';


String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

enum _CheckoutDeliverTo { myself, someoneElse }

const _chooseDriverFlag = 'client_choose_driver';

class Step2PaymentReviewPage extends ConsumerStatefulWidget {
  final String? promoCode;

  const Step2PaymentReviewPage({
    super.key,
    this.promoCode,
  });

  @override
  ConsumerState<Step2PaymentReviewPage> createState() =>
      _Step2PaymentReviewPageState();
}

class _Step2PaymentReviewPageState
    extends ConsumerState<Step2PaymentReviewPage> {
  String _selectedDeliveryOption = 'all';
  DeliveryDriver? _selectedDeliveryDriver;
  bool _isSubmittingOrder = false;
  _PromoResult? _promoResult;
  String _promoInputValue = '';
  fees.CheckoutFeeSnapshot? _lastExactFees;
  _CheckoutDeliverTo _deliverTo = _CheckoutDeliverTo.myself;
  final TextEditingController _recipientCtrl = TextEditingController();
  final TextEditingController _recipientPhoneCtrl = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final FocusNode _notesFocusNode = FocusNode();
  /// Drop-off for someone else — must NOT write [selectedLocationProvider].
  LocationModel? _recipientLocation;
  SavedAddressModel? _recipientSaved;

  @override
  void initState() {
    super.initState();
    _promoInputValue = widget.promoCode?.trim().toUpperCase() ?? '';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FeatureFlagsService.instance.refreshInBackground(force: true);
      if (FeatureFlagsService.instance.isOn(_chooseDriverFlag)) {
        ref.read(deliveryDriversProvider.notifier).refreshDeliveryDrivers();
      }
    });
  }

  @override
  void dispose() {
    _recipientCtrl.dispose();
    _recipientPhoneCtrl.dispose();
    _notesController.dispose();
    _notesFocusNode.dispose();
    super.dispose();
  }

  Map<String, dynamic>? _checkoutUser(
    AsyncValue<Map<String, dynamic>> userAsync,
  ) {
    Map<String, dynamic>? from(Map<String, dynamic>? raw) {
      if (raw == null || raw['success'] != true || raw['data'] is! Map) {
        return null;
      }
      return Map<String, dynamic>.from(raw['data'] as Map);
    }

    final live = from(userAsync.value);
    if (live != null) return live;
    return from(ref.read(clientHomeStateProvider).userData);
  }

  void _rememberExactFees(fees.CheckoutFeeSnapshot snap) {
    final current = _lastExactFees;
    final same = current != null &&
        current.deliveryFee == snap.deliveryFee &&
        current.serviceFee == snap.serviceFee &&
        current.collectFee == snap.collectFee &&
        current.distanceKm == snap.distanceKm;
    _lastExactFees = snap;
    if (same) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(fees.lastExactCheckoutFeesProvider.notifier).state = snap;
    });
  }

  bool _isValidRecipientPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 9 && digits.length <= 15;
  }

  @override
  Widget build(BuildContext context) {
    final cartService = ref.watch(cartServiceProvider);

    // ✅ EMPTY CART CHECK
    if (cartService.isEmpty) {
      return _buildEmptyCartPage(context);
    }

    final userAsync = ref.watch(currentUserProvider);
    final double baseSubtotal = cartService.subtotal;
    final feesAsync = ref.watch(fees.deliveryFeesProvider);
    final int numberOfShops = cartService.getNumberOfShops();
    final shopIds = cartService.getBusinessOwnerIds();
    final variableShopIds = cartService.getVariableBusinessOwnerIds();
    final variableItemCounts = cartService.getVariableItemCountsByShop();
    final selectedLocation = ref.watch(selectedLocationProvider);
    final deliveryLocation = _deliverTo == _CheckoutDeliverTo.someoneElse
        ? (_recipientLocation ?? selectedLocation)
        : selectedLocation;

    // The quote is kept until one of these changes. Opening this page again
    // does not ask. A normal product quantity in a shop already in the cart
    // does not ask.
    // Asks again when: the drop-off pin moves (my address, a saved address,
    // the map, or the other person's address), a shop joins or leaves the
    // cart, or a budget item is added, removed, or its quantity changes.
    AsyncValue<Map<String, dynamic>>? quoteAsync;
    if (deliveryLocation != null && shopIds.isNotEmpty) {
      quoteAsync = ref.watch(
        fees.deliveryFeeQuoteProvider(
          fees.DeliveryFeeQuoteArgs(
            latitude: deliveryLocation.latitude,
            longitude: deliveryLocation.longitude,
            businessOwnerIds: shopIds,
            variableBusinessOwnerIds: variableShopIds,
            variableItemCounts: variableItemCounts,
          ),
        ),
      );
    }

    final feeSnap = fees.resolveCheckoutFees(
      feesAsync: feesAsync,
      quoteAsync: quoteAsync,
      numberOfShops: numberOfShops,
      variableShopCount: variableShopIds.length,
      variableItemCounts: variableItemCounts,
      previous: _lastExactFees ?? ref.read(fees.lastExactCheckoutFeesProvider),
    );
    if (feeSnap.isExact && !feeSnap.isLoading) {
      _rememberExactFees(feeSnap);
    }
    final double baseDeliveryFee = feeSnap.deliveryFee;
    final double baseServiceFee = feeSnap.serviceFee;
    final double baseCollectFee = feeSnap.collectFee;
    final double subtotal = _promoResult?.subtotal ?? baseSubtotal;
    // Promo pricing from API folds collect into delivery_fee.
    final promoHasFees =
        _promoResult?.validated == true && _promoResult?.deliveryFee != null;
    final double deliveryFee =
        promoHasFees ? _promoResult!.deliveryFee! : baseDeliveryFee;
    final double serviceFee = _promoResult?.serviceFee ?? baseServiceFee;
    final double collectFee = promoHasFees ? 0.0 : baseCollectFee;
    final double total =
        _promoResult?.total ??
        (subtotal + deliveryFee + serviceFee + collectFee);

    return Scaffold(
      backgroundColor: greyBg,
      appBar: _buildAppBar(context),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          children: [
            // 1️⃣ User Info — paint the profile already on home. A slow /me
            // must not hide the name and phone.
            if (_checkoutUser(userAsync) case final checkoutUser?)
              UserInfoWidget(
                userData: checkoutUser,
                margin: const EdgeInsets.symmetric(
                  horizontal: 4,
                  vertical: 6,
                ),
                // Gift: only recipient address — hide sender address picker.
                showAddressSection:
                    _deliverTo != _CheckoutDeliverTo.someoneElse,
              ),
            const SizedBox(height: 12),

            _PromoCodeSection(
              initialCode: widget.promoCode,
              onPromoResult: (result) => setState(() => _promoResult = result),
              onPromoInputChanged: (value) {
                _promoInputValue = value;
              },
            ),
            const SizedBox(height: 12),

            _buildDeliverToSection(),
            const SizedBox(height: 12),

            OrderNotesCard(
              controller: _notesController,
              focusNode: _notesFocusNode,
              collapsible: true,
            ),
            const SizedBox(height: 12),

            ListenableBuilder(
              listenable: FeatureFlagsService.instance,
              builder: (context, _) {
                final allowChooseDriver = FeatureFlagsService.instance
                    .isOn(_chooseDriverFlag);
                return PriceBreakdownCard(
              subtotal: subtotal,
              deliveryFee: deliveryFee,
              serviceFee: serviceFee,
                  collectFee: collectFee,
              discountAmount: _promoResult?.discountAmount ?? 0.0,
              totalOverride: _promoResult?.total,
              appliedPromoCode: _promoResult?.code,
              promoScopeNote: promoScopeLine(
                _promoResult?.scope,
                _promoResult?.storeName,
                amount: _promoResult?.discountAmount ?? 0,
              ),
              promoValidated: _promoResult?.validated ?? false,
                  showDeliveryOptions: allowChooseDriver,
              selectedDeliveryOption: _selectedDeliveryOption,
              selectedDeliveryMan: _selectedDeliveryDriver?.name,
              onDeliveryOptionChanged: (option) {
                    setState(() {
                      _selectedDeliveryOption = option;
                      if (option != 'choose') {
                        _selectedDeliveryDriver = null;
                      }
                    });
                    if (option == 'choose') {
                      _selectDeliveryMan();
                    }
              },
              onSelectDeliveryMan: _selectDeliveryMan,
                  feesLoading: feeSnap.isLoading,
                  deliveryDistanceLabel: fees.formatDeliveryDistance(
                    feeSnap.distanceKm,
                  ),
                  deliveryHintKey: feeSnap.deliveryHintKey,
                  deliveryHintArgs: feeSnap.deliveryHintArgs,
                );
              },
            ),
            const SizedBox(height: 100),
          ],
        ),
      ),
      bottomNavigationBar: _buildBottomButton(
        context,
        total,
        userAsync,
        _deliverTo == _CheckoutDeliverTo.someoneElse
            ? _recipientLocation
            : selectedLocation,
        feesLoading: feeSnap.isLoading,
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
                AppRouter.goHome(const ClientHomePage());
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
    LocationModel? selectedLocation, {
    required bool feesLoading,
  }) {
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
              onPressed: _isSubmittingOrder ||
                      selectedLocation == null ||
                      feesLoading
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
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) {
        return DeliveryManSelectionWidget(
          onDeliveryManSelected: (deliveryDriver) {
            setState(() {
              _selectedDeliveryDriver = deliveryDriver;
              _selectedDeliveryOption = 'choose';
            });
          },
        );
      },
    );
  }

  Future<void> _pickRecipientOnMap() async {
    final initial = _recipientLocation ??
        ref.read(selectedLocationProvider) ??
        ref.read(currentLocationProvider).valueOrNull;

    final selected = await Navigator.push<LocationModel>(
      context,
      MaterialPageRoute(
        builder: (_) => GoogleMapsLocationPicker(initialLocation: initial),
      ),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _recipientLocation = selected;
      _recipientSaved = null;
    });
  }

  Future<void> _pickRecipientSaved() async {
    final saved = await AddressSelectionSheet.show(
      context,
      currentLocation: _recipientLocation,
      currentSavedAddressId: _recipientSaved?.id,
      matchGlobalSelectedLocation: false,
    );
    if (!mounted || saved == null) return;
    setState(() {
      _recipientLocation = saved.location;
      _recipientSaved = saved;
    });
  }

  Widget _buildRecipientLocationPicker() {
    final hasLocation = _recipientLocation != null;
    final label = _recipientSaved?.label?.trim();
    final detailAddress = _recipientLocation == null
        ? ''
        : (_recipientLocation!.fullAddress.trim().isNotEmpty
            ? _recipientLocation!.fullAddress.trim()
            : _recipientLocation!.address.trim());
    final placeholder = _tr(
      'checkout.pick_recipient_address',
      'Pick their delivery address',
    );
    final savedAsync = ref.watch(savedAddressesProvider);
    final savedCount = savedAsync.maybeWhen(
      data: (list) => list.length,
      orElse: () => 0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _tr(
            'checkout.recipient_delivery_address',
            'Their delivery address',
          ),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: greyBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: hasLocation
                  ? Colors.grey.shade300
                  : AppColors.primary.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.place_outlined,
                size: 20,
                color: hasLocation ? greyText : AppColors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: !hasLocation
                    ? Text(
                        placeholder,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (label != null && label.isNotEmpty) ...[
                            Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.black87,
                              ),
                            ),
                            if (detailAddress.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                detailAddress,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade700,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ] else
                            Text(
                              detailAddress.isNotEmpty
                                  ? detailAddress
                                  : placeholder,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Colors.black87,
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickRecipientOnMap,
                icon: const Icon(Icons.edit_location_alt, size: 16),
                label: Text(
                  hasLocation
                      ? _tr('user_info_widget.change', 'Change')
                      : _tr('checkout.new_on_map', 'New on map'),
                  style: const TextStyle(fontSize: 13),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: BorderSide(
                    color: AppColors.primary.withValues(alpha: 0.5),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: savedCount == 0 ? null : _pickRecipientSaved,
                icon: const Icon(Icons.bookmark_border, size: 16),
                label: Text(
                  '${_tr("user_info_widget.saved", "Saved")} ($savedCount)',
                  style: const TextStyle(fontSize: 13),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: primaryYellow,
                  side: BorderSide(
                    color: savedCount == 0
                        ? greyText.withValues(alpha: 0.3)
                        : primaryYellow.withValues(alpha: 0.5),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDeliverToSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _tr('checkout.who_for', 'Who is this for?'),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _CheckoutDeliverChip(
                  selected: _deliverTo == _CheckoutDeliverTo.myself,
                  icon: Icons.person_outline,
                  label: _tr('checkout.for_me', 'For me'),
                  onTap: () => setState(() {
                    _deliverTo = _CheckoutDeliverTo.myself;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _CheckoutDeliverChip(
                  selected: _deliverTo == _CheckoutDeliverTo.someoneElse,
                  icon: Icons.person_add_alt_1_outlined,
                  label: _tr('checkout.gift_someone', 'Someone else'),
                  onTap: () => setState(() {
                    _deliverTo = _CheckoutDeliverTo.someoneElse;
                  }),
                ),
              ),
            ],
          ),
          if (_deliverTo == _CheckoutDeliverTo.someoneElse) ...[
            const SizedBox(height: 12),
            Text(
              _tr(
                'checkout.gift_location_hint',
                'Only their delivery address is required.',
              ),
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 12),
            _buildRecipientLocationPicker(),
            const SizedBox(height: 12),
            TextField(
              controller: _recipientCtrl,
              textAlign: TextAlign.start,
              decoration: InputDecoration(
                labelText: _tr('checkout.recipient_name', 'Recipient name'),
                hintText: _tr('checkout.recipient_hint', 'e.g. Amina'),
                filled: true,
                fillColor: greyBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _recipientPhoneCtrl,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.start,
              decoration: InputDecoration(
                labelText: _tr('checkout.recipient_phone', 'Recipient phone'),
                hintText: _tr('checkout.recipient_phone_hint', '06XXXXXXXX'),
                helperText: _tr(
                  'checkout.recipient_phone_helper',
                  'Driver needs this to reach the recipient',
                ),
                filled: true,
                fillColor: greyBg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _processOrder() async {
    if (_deliverTo == _CheckoutDeliverTo.someoneElse) {
      if (_recipientCtrl.text.trim().isEmpty) {
        AppAnalytics.placeOrderFailed(reason: 'recipient_name');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tr('checkout.recipient_required', 'Who should receive it?'),
            ),
          ),
        );
        return;
      }
      if (!_isValidRecipientPhone(_recipientPhoneCtrl.text)) {
        AppAnalytics.placeOrderFailed(reason: 'recipient_phone');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tr(
                'checkout.recipient_phone_required',
                'Enter the recipient phone number',
              ),
            ),
          ),
        );
        return;
      }
      if (_recipientLocation == null) {
        AppAnalytics.placeOrderFailed(reason: 'recipient_location');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _tr(
                'checkout.recipient_location_required',
                'Pick their delivery address',
              ),
            ),
          ),
        );
        return;
      }
    }

    final cartService = ref.read(cartServiceProvider);
    final userAsync = ref.read(currentUserProvider);

    // Validation
    final userData = userAsync.value;
    if (userData == null || userData['success'] != true) {
      AppAnalytics.placeOrderFailed(reason: 'login_required');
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

    // Delivery pin: recipient when gift, otherwise my selected location.
    final locationService = ref.read(locationServiceProvider);
    final myLocation = ref.read(selectedLocationProvider);
    final currentLocation = locationService.lastKnownLocation;
    final LocationModel? locationToUse =
        _deliverTo == _CheckoutDeliverTo.someoneElse
            ? _recipientLocation
            : (myLocation ?? currentLocation);

    if (locationToUse == null) {
      AppAnalytics.placeOrderFailed(reason: 'location_not_set');
      _showLocationNotSetDialog();
      return;
    }

    // If using live location for "for me", ensure it's recent.
    if (_deliverTo == _CheckoutDeliverTo.myself &&
        myLocation == null &&
        !locationToUse.isRecent) {
      AppAnalytics.placeOrderFailed(reason: 'location_expired');
      _showLocationExpiredDialog();
      return;
    }

    final serviceArea = ServiceAreasConfig.checkLocation(locationToUse);
    if (!serviceArea.isAvailable) {
      AppAnalytics.placeOrderFailed(reason: 'out_of_service_area');
      _showServiceAreaUnavailableDialog(serviceArea);
      return;
    }

    // Driver pick UI is hidden; do not block checkout on missing driver.
    // Logic still supports _selectedDeliveryOption == 'choose' if re-enabled later.

    final typedPromoCode = _promoInputValue.trim().toUpperCase();
    final appliedPromoCode = _promoResult?.validated == true
        ? _promoResult!.code.trim().toUpperCase()
        : '';
    if (typedPromoCode.isNotEmpty && typedPromoCode != appliedPromoCode) {
      AppAnalytics.placeOrderFailed(reason: 'promo_not_applied');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _tr(
              'checkout.apply_promo_before_order',
              'Please apply or remove the promo code before creating the order.',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    AppAnalytics.placeOrderTap(
      total: cartService.subtotal,
      isGift: _deliverTo == _CheckoutDeliverTo.someoneElse,
      promoApplied: appliedPromoCode.isNotEmpty,
    );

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
      final hasProducts =
          orderData['products'] is List &&
          (orderData['products'] as List).isNotEmpty;
      final hasPacks =
          orderData['packs'] is List && (orderData['packs'] as List).isNotEmpty;
      if (!hasProducts && !hasPacks) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
        AppAnalytics.placeOrderFailed(reason: 'empty_cart');
        MessageHandler.showMessage(context, 'cart.empty');
        return;
      }

      // Submit order
      final orderResult = await ref.read(createOrderProvider(orderData).future);

      if (orderResult['success'] == true) {
        final apiResponse = orderResult['data'] ?? orderResult;
        AppAnalytics.placeOrderSuccess(
          orderId: apiResponse is Map
              ? (apiResponse['order_id'] ?? apiResponse['id'])
              : null,
        );
        // Budget lines are prepaid and part of this order — clear full cart.
        await cartService.clearCart();

        Navigator.of(context).pop(); // Close loading

        // Navigate to confirmation (reuse existing widget)
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => Step3OrderConfirmationPage(orderData: apiResponse),
          ),
        );
      } else {
        Navigator.of(context).pop();
        AppAnalytics.placeOrderFailed(
          reason: orderResult['error_key']?.toString() ?? 'api_error',
        );
        MessageHandler.showMessageFromResponse(context, orderResult);
      }
    } catch (e) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }

      if (e is DioException) {
        final errorKey = ErrorMapper.handleDioError(e);
        AppAnalytics.placeOrderFailed(reason: errorKey);
        MessageHandler.showMessage(context, errorKey);
      } else {
        final errorKey = ErrorMapper.handleGenericError(e);
        AppAnalytics.placeOrderFailed(reason: errorKey);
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

    final allowChooseDriver =
        FeatureFlagsService.instance.isOn(_chooseDriverFlag);
    final deliveryDriverId =
        allowChooseDriver &&
            _selectedDeliveryOption == 'choose' &&
            _selectedDeliveryDriver != null
        ? _selectedDeliveryDriver!.id
        : null;

    final orderFormat = cartService.toOrderFormat(
      promoCode: _promoResult?.validated == true ? _promoResult?.code : null,
    );
    final addressDetails = await _resolveAddressDetails(location);
    final locationName =
        _cleanNullable(addressDetails.locationName) ??
        _cleanNullable(location.street) ??
        _cleanNullable(fullAddress) ??
        _cleanNullable(location.address) ??
        _cleanNullable(location.city) ??
        '';

    // Delivery pin = recipient for gift / someone else. No sender GPS required.
    final giftNotes = <String>[];
    final isGift = _deliverTo == _CheckoutDeliverTo.someoneElse;
    final recipientName = isGift ? _recipientCtrl.text.trim() : '';
    final recipientPhone = isGift ? _recipientPhoneCtrl.text.trim() : '';
    final savedNotes = _cleanNullable(addressDetails.locationNotes);
    if (savedNotes != null) giftNotes.add(savedNotes);
    final mergedLocationNotes =
        giftNotes.isEmpty ? null : giftNotes.join('\n');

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
      if (mergedLocationNotes != null) "location_notes": mergedLocationNotes,
      if (isGift) "is_gift": true,
      if (isGift && recipientName.isNotEmpty) "recipient_name": recipientName,
      if (isGift && recipientPhone.isNotEmpty)
        "recipient_phone": recipientPhone,
      if (orderFormat['products'] is List) "products": orderFormat['products'],
      if (orderFormat['packs'] is List) "packs": orderFormat['packs'],
      if (orderFormat['promo_code'] != null)
        "promo_code": orderFormat['promo_code'],
      if (_notesController.text.trim().isNotEmpty)
        "additional_notes": _notesController.text.trim(),
      if (_notesController.text.trim().isNotEmpty)
        "notes": _notesController.text.trim(),
    };
  }

  Future<_AddressDetailsPayload> _resolveAddressDetails(
    LocationModel location,
  ) async {
    try {
      final savedAddresses = await ref.read(savedAddressesProvider.future);
      final matched = _findMatchingSavedAddress(savedAddresses, location);

      if (matched == null) {
        return const _AddressDetailsPayload();
      }

      return _AddressDetailsPayload(
        locationName: _cleanNullable(matched.label),
        floor: _cleanNullable(matched.apartmentFloor),
        buildingName: _cleanNullable(matched.buildingName),
        locationNotes: _cleanNullable(matched.additionalNotes),
      );
    } catch (_) {
      return const _AddressDetailsPayload();
    }
  }

  SavedAddressModel? _findMatchingSavedAddress(
    List<SavedAddressModel> savedAddresses,
    LocationModel location,
  ) {
    for (final addr in savedAddresses) {
      if (_isSameCoordinate(addr.location.latitude, location.latitude) &&
          _isSameCoordinate(addr.location.longitude, location.longitude)) {
        return addr;
      }
    }

    final targetAddress = _normalizeAddress(location.address);
    if (targetAddress.isNotEmpty) {
      for (final addr in savedAddresses) {
        if (_normalizeAddress(addr.location.address) == targetAddress) {
          return addr;
        }
      }
    }

    final targetStreet = _normalizeAddress(location.street);
    if (targetStreet.isNotEmpty) {
      for (final addr in savedAddresses) {
        if (_normalizeAddress(addr.location.street) == targetStreet) {
          return addr;
        }
      }
    }

    return null;
  }

  bool _isSameCoordinate(double a, double b) {
    return (a - b).abs() <= 0.0002;
  }

  String _normalizeAddress(String? value) {
    if (value == null) return '';
    return value.trim().toLowerCase();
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
  final String? locationName;
  final String? floor;
  final String? buildingName;
  final String? locationNotes;

  const _AddressDetailsPayload({
    this.locationName,
    this.floor,
    this.buildingName,
    this.locationNotes,
  });
}

// ─────────────────────────────────────────────────────────
// Data class that holds a validated promo result
// ─────────────────────────────────────────────────────────
class _PromoResult {
  final String code;
  final bool validated;
  final double? subtotal;
  final double? deliveryFee;
  final double? serviceFee;
  final double? total;
  final double discountAmount;
  final String? scope;
  final String? storeName;

  const _PromoResult({
    required this.code,
    required this.validated,
    this.subtotal,
    this.deliveryFee,
    this.serviceFee,
    this.total,
    this.discountAmount = 0.0,
    this.scope,
    this.storeName,
  });
}

// ─────────────────────────────────────────────────────────
// Self-contained promo section — collapsed until tapped
// Only this widget rebuilds while the user types
// ─────────────────────────────────────────────────────────
class _PromoCodeSection extends ConsumerStatefulWidget {
  final String? initialCode;
  final ValueChanged<_PromoResult?> onPromoResult;
  final ValueChanged<String> onPromoInputChanged;

  const _PromoCodeSection({
    required this.onPromoResult,
    required this.onPromoInputChanged,
    this.initialCode,
  });

  @override
  ConsumerState<_PromoCodeSection> createState() => _PromoCodeSectionState();
}

class _PromoCodeSectionState extends ConsumerState<_PromoCodeSection> {
  late final TextEditingController _controller;
  bool _expanded = false;
  bool _isApplying = false;
  _PromoResult? _result;
  String? _hint;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCode?.trim().toUpperCase();
    _controller = TextEditingController(text: initial ?? '');
    _controller.addListener(_handlePromoInputChanged);
    widget.onPromoInputChanged(_controller.text);
    if (initial != null && initial.isNotEmpty) {
      _expanded = true;
      _hint = _tr('checkout.promo_pending', 'Promo code is ready to validate.');
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_handlePromoInputChanged);
    _controller.dispose();
    super.dispose();
  }

  void _handlePromoInputChanged() {
    widget.onPromoInputChanged(_controller.text);
    final current = _controller.text.trim().toUpperCase();
    if (_result != null && current != _result!.code) {
      setState(() {
        _result = null;
        _hint = current.isEmpty
            ? null
            : _tr('checkout.promo_pending', 'Promo code is ready to validate.');
      });
      widget.onPromoResult(null);
    }
  }

  double _pd(dynamic v) => double.tryParse(v?.toString() ?? '0') ?? 0.0;

  Future<void> _apply() async {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _hint = _tr('checkout.promo_empty', 'Enter a promo code first');
        _result = null;
      });
      widget.onPromoResult(null);
      return;
    }

    final code = raw.toUpperCase();
    _controller.text = code;

    final cartService = ref.read(cartServiceProvider);
    final businessOwnerIds = cartService.getBusinessOwnerIds();
    if (businessOwnerIds.isEmpty) {
      setState(() {
        _hint = _tr('cart.empty', 'Cart is empty');
        _result = null;
      });
      widget.onPromoResult(null);
      return;
    }

    setState(() {
      _isApplying = true;
      _result = null;
      _hint = _tr('checkout.promo_checking', 'Checking promo code...');
    });
    widget.onPromoResult(null);

    final response = await ref.read(orderRepositoryProvider).validatePromoCode({
      'code': code,
      'subtotal': cartService.subtotal,
      'business_owner_ids': businessOwnerIds,
      'store_subtotals': cartService.storeProductSubtotals(),
    });

    if (!mounted) return;

    if (response['success'] == true) {
      final pricing = response['pricing'] as Map<String, dynamic>? ?? const {};
      final s = _pd(pricing['subtotal_price']);
      final d = _pd(pricing['delivery_fee']);
      final sv = _pd(pricing['service_fee']);
      final t = _pd(pricing['total_price']);
      final disc = _pd(pricing['discount_amount']);
      final scope = pricing['promo_scope']?.toString();
      final storeName = pricing['promo_store_name']?.toString();

      final result = _PromoResult(
        code: code,
        validated: true,
        subtotal: s > 0 ? s : null,
        deliveryFee: d > 0 ? d : null,
        serviceFee: sv > 0 ? sv : null,
        total: t > 0 ? t : null,
        discountAmount: disc,
        scope: scope,
        storeName: storeName,
      );
      setState(() {
        _isApplying = false;
        _result = result;
        _hint = _tr(
          'checkout.promo_applied_success',
          'Promo code applied successfully.',
        );
      });
      widget.onPromoResult(result);
    } else {
      setState(() {
        _isApplying = false;
        _result = null;
        _hint = _tr(
          'checkout.invalid_promo',
          'Promo code is invalid or expired',
        );
      });
      widget.onPromoResult(null);
    }
  }

  void _remove() {
    _controller.clear();
    setState(() {
      _result = null;
      _hint = null;
    });
    widget.onPromoResult(null);
  }

  @override
  Widget build(BuildContext context) {
    final isValidated = _result?.validated == true;
    return Container(
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Header row (always visible) ──────────────────
          InkWell(
            onTap: _isApplying
                ? null
                : () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: isValidated
                          ? Colors.green.shade50
                          : primaryYellow.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      isValidated
                          ? Icons.check_circle_outline
                          : Icons.local_offer_outlined,
                      size: 16,
                      color: isValidated
                          ? Colors.green.shade700
                          : primaryYellow,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _tr('checkout.have_a_promo_code', 'لديك رمز تخفيض؟'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: black,
                          ),
                        ),
                        if (isValidated)
                          Text(
                            '${_result!.code}  ✓',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.green.shade700,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (isValidated)
                    GestureDetector(
                      onTap: _remove,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: secondaryRed.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _tr('checkout.remove_promo', 'إزالة'),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: secondaryRed,
                          ),
                        ),
                      ),
                    )
                  else
                    AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(
                        Icons.keyboard_arrow_down,
                        size: 20,
                        color: greyText,
                      ),
                    ),
                ],
              ),
            ),
          ),
          // ── Expandable input area ─────────────────────────
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            child: _expanded
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Divider(height: 1),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _controller,
                          textCapitalization: TextCapitalization.characters,
                          decoration: InputDecoration(
                            hintText: _tr(
                              'checkout.enter_promo_code',
                              'أدخل رمز التخفيض',
                            ),
                            prefixIcon: const Icon(
                              Icons.local_offer_outlined,
                              size: 18,
                            ),
                            isDense: true,
                            filled: true,
                            fillColor: const Color(0xFFF9F9F9),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: Colors.grey.shade300,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: Colors.grey.shade300,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(
                                color: primaryYellow,
                                width: 1.5,
                              ),
                            ),
                            suffixIcon: _isApplying
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : TextButton(
                                    onPressed: _apply,
                                    child: Text(
                                      _tr('checkout.apply_promo', 'تطبيق'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: primaryYellow,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        if (!isValidated && !_isApplying && _hint != null) ...[
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 13,
                                color: secondaryRed,
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  _hint!,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: secondaryRed,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

class _CheckoutDeliverChip extends StatelessWidget {
  const _CheckoutDeliverChip({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.1)
          : Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.55)
                  : Colors.grey.shade300,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? AppColors.primary : Colors.grey.shade700,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                    color: selected ? AppColors.primary : Colors.black87,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
