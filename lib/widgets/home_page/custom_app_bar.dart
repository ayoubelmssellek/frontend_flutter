import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/pages/home/search_page.dart';
import 'package:food_app/services/location/address_selection_sheet.dart';
import 'package:food_app/widgets/location/google_maps_picker.dart';
import 'package:food_app/services/location/location_permission_handler.dart';
import 'package:food_app/pages/notifications/notifications_page.dart';
import 'package:food_app/providers/notifications_providers.dart';
import '../../providers/location_provider.dart';
import '../../config/service_areas_config.dart';
import 'package:food_app/theme/app_colors.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class LocationAppBar extends ConsumerStatefulWidget {
  const LocationAppBar({super.key});

  @override
  ConsumerState<LocationAppBar> createState() => _LocationAppBarState();
}

class _LocationAppBarState extends ConsumerState<LocationAppBar>
    with WidgetsBindingObserver {
  final LocationPermissionHandler _permissionHandler =
      LocationPermissionHandler();
  bool _hasShownInitialDialog = false;
  bool _isWaitingForGPS = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _autoFetchLocationIfNeeded();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    if (state == AppLifecycleState.resumed && _isWaitingForGPS) {
      _checkAndFetchLocation();
    }
  }

  Future<void> _checkAndFetchLocation() async {
    if (!mounted) return;

    if (_permissionHandler.isPermissionFlowInProgress) return;

    final result = await _permissionHandler.resumeAfterGpsSettings(context);
    _isWaitingForGPS = false;

    if (result == LocationPermissionResult.granted && mounted) {
      try {
        await ref.read(locationActionsProvider).getCurrentLocation();
      } catch (_) {}
    }
  }

  Future<void> _autoFetchLocationIfNeeded() async {
    if (_hasShownInitialDialog) return;

    final lastKnown = ref.read(lastKnownLocationProvider);
    final selectedLocation = ref.read(selectedLocationProvider);

    if (lastKnown != null || selectedLocation != null) {
      return;
    }

    _hasShownInitialDialog = true;
    _isWaitingForGPS = true;

    final result = await _permissionHandler.requestLocationAccess(context);

    if (!mounted) return;

    if (result == LocationPermissionResult.granted) {
      _isWaitingForGPS = false;
      try {
        await ref.read(locationActionsProvider).getCurrentLocation();
      } catch (_) {}
    } else {
      _isWaitingForGPS = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locationAsync = ref.watch(currentLocationProvider);
    final lastKnown = ref.watch(lastKnownLocationProvider);
    final selectedLocation = ref.watch(selectedLocationProvider);
    final serviceArea = ref.watch(currentServiceAreaProvider);
    final isInServiceArea = serviceArea?.isAvailable ?? true;

    String displayText = _tr('maps.select_location', 'اختر الموقع');
    bool showLoading = false;

    if (selectedLocation != null) {
      displayText = selectedLocation.fullAddress;
    } else {
      locationAsync.when(
        data: (location) {
          if (location != null) {
            displayText = location.fullAddress;
          } else if (lastKnown != null) {
            displayText = lastKnown.fullAddress;
          }
        },
        loading: () {
          if (lastKnown != null) {
            displayText = lastKnown.fullAddress;
          } else {
            displayText = _tr('maps.getting_location', 'جاري التحديد...');
            showLoading = true;
          }
        },
        error: (_, __) {
          if (lastKnown != null) {
            displayText = lastKnown.fullAddress;
          } else {
            displayText = _tr('maps.location_error', 'خطأ');
          }
        },
      );
    }

    final notificationsAsync = ref.watch(notificationsProvider);
    final unreadCount = notificationsAsync.maybeWhen(
      data: (state) => state.unreadCount,
      orElse: () => 0,
    );

    final screenWidth = MediaQuery.sizeOf(context).width;
    // Location stays start-aligned; must not grow past the app bar midpoint.
    final locationMaxWidth = (screenWidth / 2) - 16;

    return SafeArea(
      // extendBody puts the floating bar height into body padding.
      // A bottom SafeArea here opens a yellow gap above the category tiles.
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: locationMaxWidth),
              child: GestureDetector(
                onTap: () => _openLocationOptions(context),
                behavior: HitTestBehavior.opaque,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _tr('maps.deliver_to', 'التوصيل إلى'),
                      style: TextStyle(
                        fontSize: 11,
                        color: greyText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.location_on,
                          color: isInServiceArea
                              ? AppColors.navy
                              : AppColors.error,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        if (showLoading) ...[
                          SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: isInServiceArea
                                  ? AppColors.navy
                                  : AppColors.error,
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Flexible(
                          child: Text(
                            displayText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: isInServiceArea ? black : AppColors.error,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: isInServiceArea
                              ? AppColors.navy
                              : AppColors.error,
                          size: 18,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: _tr('home_page.search', 'Search'),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SearchPage()),
                );
              },
              icon: const Icon(
                Icons.search_rounded,
                color: black,
                size: 24,
              ),
            ),
            IconButton(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NotificationsPage(),
                  ),
                );
              },
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(
                    Icons.notifications_rounded,
                    color: black,
                    size: 24,
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      top: -4,
                      right: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: secondaryRed,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          unreadCount > 9 ? '9+' : unreadCount.toString(),
                          style: const TextStyle(
                            color: white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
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

  Future<void> _openLocationOptions(BuildContext context) async {
    final savedAddresses = await ref.read(savedAddressesProvider.future);

    if (savedAddresses.isEmpty) {
      _openMapPicker(context);
    } else {
      _showLocationOptionsSheet(context);
    }
  }

  void _showLocationOptionsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 16),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  _tr('location_options.title', 'اختر موقعك'),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: primaryYellow.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.bookmark, color: primaryYellow, size: 22),
                ),
                title: Text(
                  _tr('location_options.saved_addresses', 'العناوين المحفوظة'),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () async {
                  Navigator.pop(context);

                  final selected = await AddressSelectionSheet.show(context);

                  if (selected != null) {
                    ref
                        .read(locationActionsProvider)
                        .selectLocation(selected.location);

                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            '${_tr("common.selected", "تم اختيار")}: ${selected.label}',
                            style: const TextStyle(color: white),
                          ),
                          backgroundColor: Colors.green,
                          duration: const Duration(seconds: 2),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    }
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: secondaryRed.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.add_location_alt,
                    color: secondaryRed,
                    size: 22,
                  ),
                ),
                title: Text(
                  _tr('location_options.add_new', 'إضافة عنوان جديد'),
                ),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {
                  Navigator.pop(context);
                  _openMapPicker(context);
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openMapPicker(BuildContext context) async {
    final currentLocation =
        ref.read(selectedLocationProvider) ??
        ref.read(lastKnownLocationProvider);

    final selectedLocation = await Navigator.push<LocationModel>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            GoogleMapsLocationPicker(initialLocation: currentLocation),
      ),
    );

    if (selectedLocation != null) {
      ref.read(locationActionsProvider).selectLocation(selectedLocation);
    }
  }
}
