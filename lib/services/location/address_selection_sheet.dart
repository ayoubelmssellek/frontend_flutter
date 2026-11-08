import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/providers/location_provider.dart';
import 'saved_addresses_screen.dart';
import 'package:food_app/theme/app_colors.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class AddressSelectionSheet extends ConsumerWidget {
  const AddressSelectionSheet({
    super.key,
    this.currentLocation,
    this.currentSavedAddressId,
    this.matchGlobalSelectedLocation = true,
  });

  /// When set (e.g. create-request local pick), prefer this over global provider.
  final LocationModel? currentLocation;
  final String? currentSavedAddressId;

  /// When false (gift / someone-else / request destinations), do not treat the
  /// user's main [selectedLocationProvider] as the highlighted selection.
  final bool matchGlobalSelectedLocation;

  static Future<SavedAddressModel?> show(
    BuildContext context, {
    LocationModel? currentLocation,
    String? currentSavedAddressId,
    bool matchGlobalSelectedLocation = true,
  }) async {
    return await showModalBottomSheet<SavedAddressModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AddressSelectionSheet(
        currentLocation: currentLocation,
        currentSavedAddressId: currentSavedAddressId,
        matchGlobalSelectedLocation: matchGlobalSelectedLocation,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedAddressesAsync = ref.watch(savedAddressesProvider);
    final providerLocation = ref.watch(selectedLocationProvider);
    final selectedLocation = currentLocation ??
        (matchGlobalSelectedLocation ? providerLocation : null);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.7,
      ),
      decoration: const BoxDecoration(
        color: white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: lightGrey,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _tr('address_selection.title', 'اختر عنوان التوصيل'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: black,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: savedAddressesAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (_, __) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      _tr('address_selection.error', 'خطأ في تحميل العناوين'),
                      style: const TextStyle(color: greyText),
                    ),
                  ),
                ),
                data: (addresses) {
                  if (addresses.isEmpty) {
                    return _buildEmptyState(context);
                  }

                  return ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: addresses.length,
                    itemBuilder: (context, index) {
                      final address = addresses[index];
                      final byId = currentSavedAddressId != null &&
                          address.id == currentSavedAddressId;
                      final byCoords = selectedLocation != null &&
                          _sameCoord(
                            selectedLocation.latitude,
                            address.location.latitude,
                          ) &&
                          _sameCoord(
                            selectedLocation.longitude,
                            address.location.longitude,
                          );
                      final isSelected = byId || byCoords;

                      return _buildAddressItem(context, address, isSelected);
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const SavedAddressesScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.add_location_alt_outlined, size: 20),
                  label: Text(
                    _tr('address_selection.manage', 'إدارة العناوين'),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: secondaryRed,
                    side: const BorderSide(color: secondaryRed),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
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

  static bool _sameCoord(double a, double b) => (a - b).abs() <= 0.0002;

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.location_off_outlined, size: 60, color: greyText),
            const SizedBox(height: 16),
            Text(
              _tr('address_selection.no_addresses', 'لا توجد عناوين محفوظة'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: black,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _tr('address_selection.add_first', 'أضف عنوانك الأول'),
              style: const TextStyle(fontSize: 13, color: greyText),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddressItem(
    BuildContext context,
    SavedAddressModel address,
    bool isSelected,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: isSelected ? AppColors.surfaceStrong : white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected ? AppColors.primary : AppColors.hairlineSoft,
          width: isSelected ? 2 : 1,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: isSelected
                ? AppColors.primary.withValues(alpha: 0.15)
                : primaryYellow.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: Icon(
              address.icon,
              size: 20,
              color: isSelected ? AppColors.primary : greyText,
            ),
          ),
        ),
        title: Text(
          address.label,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: isSelected ? AppColors.primary : black,
          ),
        ),
        subtitle: Text(
          address.fullAddress,
          style: const TextStyle(fontSize: 12, color: greyText),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: isSelected
            ? const Icon(Icons.check_circle, color: AppColors.primary, size: 24)
            : const Icon(Icons.arrow_forward_ios, size: 16, color: greyText),
        onTap: () => Navigator.pop(context, address),
      ),
    );
  }
}
