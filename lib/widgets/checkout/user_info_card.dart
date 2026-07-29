import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/services/location/address_selection_sheet.dart';

import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/widgets/location/google_maps_picker.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'verification_dialog.dart';
import 'package:food_app/theme/app_colors.dart';


String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class UserInfoWidget extends ConsumerStatefulWidget {
  final Map<String, dynamic> userData;
  final EdgeInsetsGeometry? margin;
  /// Override the “Delivery to” section title (e.g. “Your location” for gifts).
  final String? addressSectionTitle;
  /// When false, hide map/saved pickers (read-only address display).
  final bool allowChangeAddress;
  /// When false, hide the delivery-address block (gift: only recipient address).
  final bool showAddressSection;

  const UserInfoWidget({
    super.key,
    required this.userData,
    this.margin,
    this.addressSectionTitle,
    this.allowChangeAddress = true,
    this.showAddressSection = true,
  });

  @override
  ConsumerState<UserInfoWidget> createState() => _UserInfoWidgetState();
}

class _UserInfoWidgetState extends ConsumerState<UserInfoWidget> {
  Map<String, dynamic>? _currentUserData;
  Timer? _verificationDialogTimer;
  bool _hasAutoDialogBeenShown = false;

  @override
  void initState() {
    super.initState();
    _currentUserData = widget.userData;

    // Show verification dialog if user is unverified
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final status = _currentUserData?['status']?.toString() ?? 'unverified';
      if ((status == 'unverified' || status == 'pending') &&
          !_hasAutoDialogBeenShown) {
        _verificationDialogTimer = Timer(const Duration(seconds: 2), () {
          if (mounted && !_hasAutoDialogBeenShown) {
            _showVerificationDialog(autoShow: true);
            _hasAutoDialogBeenShown = true;
          }
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshUserDataOnReturn();
    });
  }

  Future<void> _refreshUserDataOnReturn() async {
    try {
      final currentStatus =
          _currentUserData?['status']?.toString() ?? 'unverified';
      if (currentStatus == 'unverified' || currentStatus == 'pending') {
        final freshUserData = await ref.refresh(currentUserProvider.future);

        if (freshUserData != null && freshUserData['success'] == true) {
          setState(() {
            _currentUserData = freshUserData['data'];
          });
        }
      }
    } catch (e) {
      // Handle silently
    }
  }

  void _showVerificationDialog({bool autoShow = false}) {
    final status = _currentUserData?['status']?.toString() ?? 'unverified';

    if (status == 'approved') return;

    if (autoShow) {
      _hasAutoDialogBeenShown = true;
    }

    if (_currentUserData != null && mounted) {
      _verificationDialogTimer?.cancel();
      VerificationDialog.showVerificationRequiredDialog(
        context,
        _currentUserData!,
        ref,
      );
    }
  }

  // Open Google Maps picker to add/change address
  Future<void> _changeAddress() async {
    final selectedLocation = await Navigator.push<LocationModel>(
      context,
      MaterialPageRoute(builder: (context) => const GoogleMapsLocationPicker()),
    );

    if (selectedLocation != null) {
      // Update selected location
      ref.read(locationActionsProvider).selectLocation(selectedLocation);
    }
  }

  // Open saved addresses selection sheet
  Future<void> _selectFromSavedAddresses() async {
    final selected = await AddressSelectionSheet.show(context);

    if (selected != null) {
      // Update selected location
      ref.read(locationActionsProvider).selectLocation(selected.location);
    }
  }

  @override
  void dispose() {
    _verificationDialogTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userName =
        _currentUserData?['name']?.toString() ??
        _tr('user_info_widget.user', 'مستخدم');
    final userPhone =
        _currentUserData?['number_phone']?.toString() ??
        _tr('user_info_widget.phone_not_available', 'الهاتف غير متوفر');

    // Watch location state
    final selectedLocation = ref.watch(selectedLocationProvider);
    final serviceArea = ref.watch(currentServiceAreaProvider);
    final savedAddressesAsync = ref.watch(savedAddressesProvider);

    // Check if selected location is from a saved address
    SavedAddressModel? matchingSavedAddress;
    savedAddressesAsync.whenData((addresses) {
      if (selectedLocation != null) {
        for (var addr in addresses) {
          if (addr.location.latitude == selectedLocation.latitude &&
              addr.location.longitude == selectedLocation.longitude) {
            matchingSavedAddress = addr;
            break;
          }
        }
      }
    });

    final isInServiceArea = serviceArea?.isAvailable ?? true;

    return Container(
      margin: widget.margin ?? const EdgeInsets.all(16),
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
          // User Info Section
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.person_outline, size: 18, color: greyText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        userName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: black,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.phone_rounded, size: 16, color: greyText),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        userPhone,
                        style: const TextStyle(color: greyText, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (widget.showAddressSection) ...[
          const Divider(height: 1),

          // Delivery Address Section
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.location_on,
                      size: 18,
                      color: isInServiceArea ? secondaryRed : AppColors.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.addressSectionTitle ??
                          _tr('user_info_widget.delivery_to', 'التوصيل إلى'),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: greyText,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 10),

                // Address display card
                GestureDetector(
                  onTap: widget.allowChangeAddress
                      ? _selectFromSavedAddresses
                      : null,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isInServiceArea
                          ? lightGrey
                          : AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: !isInServiceArea
                          ? Border.all(color: AppColors.primary, width: 1.5)
                          : null,
                    ),
                    child: Row(
                      children: [
                        // Address icon
                        if (matchingSavedAddress != null)
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: primaryYellow.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Icon(
                                matchingSavedAddress!.icon,
                                size: 20,
                                color: greyText,
                              ),
                            ),
                          )
                        else
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color:
                                  (isInServiceArea ? greyText : AppColors.primary)
                                      .withOpacity(0.15),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              Icons.location_on_outlined,
                              size: 20,
                              color: isInServiceArea ? greyText : AppColors.primary,
                            ),
                          ),

                        const SizedBox(width: 12),

                        // Address text
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (matchingSavedAddress != null) ...[
                                Text(
                                  matchingSavedAddress!.label,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: isInServiceArea
                                        ? black
                                        : AppColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                              ],
                              Text(
                                selectedLocation?.toString() ??
                                    _tr(
                                      'user_info_widget.select_address',
                                      'اختر عنوان التوصيل',
                                    ),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isInServiceArea
                                      ? greyText
                                      : AppColors.primary,
                                  fontWeight: selectedLocation == null
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 8),

                        // Change arrow
                        if (widget.allowChangeAddress)
                          Icon(
                            Icons.arrow_forward_ios,
                            size: 14,
                            color: greyText,
                          ),
                      ],
                    ),
                  ),
                ),

                // Service area warning
                if (!isInServiceArea && serviceArea != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.primary.withOpacity(0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: AppColors.primary,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _tr(
                              'user_info_widget.outside_service_area',
                              'خارج منطقة الخدمة - لا يمكن تقديم الطلب',
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (widget.allowChangeAddress) ...[
                  const SizedBox(height: 12),

                  // Action buttons
                  Row(
                    children: [
                      // Change address button
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _changeAddress,
                          icon: const Icon(Icons.edit_location_alt, size: 16),
                          label: Text(
                            _tr('user_info_widget.change', 'تغيير'),
                            style: const TextStyle(fontSize: 13),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: secondaryRed,
                            side: BorderSide(
                              color: secondaryRed.withOpacity(0.5),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ),

                      const SizedBox(width: 10),

                      // Saved addresses button
                      Expanded(
                        child: savedAddressesAsync.when(
                          data: (addresses) => OutlinedButton.icon(
                            onPressed: addresses.isEmpty
                                ? null
                                : _selectFromSavedAddresses,
                            icon: const Icon(Icons.bookmark_border, size: 16),
                            label: Text(
                              '${_tr("user_info_widget.saved", "المحفوظة")} (${addresses.length})',
                              style: const TextStyle(fontSize: 13),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: primaryYellow,
                              side: BorderSide(
                                color: addresses.isEmpty
                                    ? greyText.withOpacity(0.3)
                                    : primaryYellow.withOpacity(0.5),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          loading: () => OutlinedButton.icon(
                            onPressed: null,
                            icon: const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            label: Text(
                              _tr("user_info_widget.saved", "المحفوظة"),
                              style: const TextStyle(fontSize: 13),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          error: (_, __) => const SizedBox.shrink(),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          ],
        ],
      ),
    );
  }
}
