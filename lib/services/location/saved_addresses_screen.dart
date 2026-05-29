import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/widgets/location/google_maps_picker.dart';

// Colors
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);
const Color darkGrey = Color(0xFF424242);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class SavedAddressesScreen extends ConsumerWidget {
  const SavedAddressesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedAddressesAsync = ref.watch(savedAddressesProvider);

    return Scaffold(
      backgroundColor: white,
      appBar: AppBar(
        title: Text(
          _tr('saved_addresses.title', 'العناوين المحفوظة'),
          style: const TextStyle(color: black, fontWeight: FontWeight.bold),
        ),
        backgroundColor: primaryYellow,
        elevation: 0,
        iconTheme: const IconThemeData(color: black),
      ),
      body: savedAddressesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(
          child: Text(_tr('saved_addresses.error', 'خطأ في تحميل العناوين')),
        ),
        data: (addresses) {
          if (addresses.isEmpty) {
            return _buildEmptyState(context, ref);
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: addresses.length,
            itemBuilder: (context, index) {
              final address = addresses[index];
              return _buildAddressCard(context, ref, address);
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addNewAddress(context, ref),
        backgroundColor: secondaryRed,
        icon: const Icon(Icons.add, color: white),
        label: Text(
          _tr('saved_addresses.add_new', 'إضافة عنوان'),
          style: const TextStyle(color: white, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, WidgetRef ref) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: lightGrey,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.location_on_outlined,
                size: 60,
                color: greyText,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _tr('saved_addresses.no_addresses', 'لا توجد عناوين محفوظة'),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: black,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _tr(
                'saved_addresses.add_first',
                'أضف عنوانك الأول لتسهيل الطلبات',
              ),
              style: const TextStyle(fontSize: 14, color: greyText),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            ElevatedButton.icon(
              onPressed: () => _addNewAddress(context, ref),
              icon: const Icon(Icons.add),
              label: Text(_tr('saved_addresses.add_address', 'إضافة عنوان')),
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                foregroundColor: white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 14,
                ),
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

  Widget _buildAddressCard(
    BuildContext context,
    WidgetRef ref,
    SavedAddressModel address,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: lightGrey,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: primaryYellow.withOpacity(0.2),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(child: Icon(address.icon, size: 24, color: darkGrey)),
        ),
        title: Text(
          address.label,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: black,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              address.fullAddress,
              style: const TextStyle(fontSize: 13, color: greyText),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        trailing: PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert),
          onSelected: (value) {
            if (value == 'select') {
              _selectAddress(ref, address);
              Navigator.pop(context);
            } else if (value == 'delete') {
              _deleteAddress(context, ref, address);
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: 'select',
              child: Row(
                children: [
                  const Icon(Icons.check_circle_outline, size: 20),
                  const SizedBox(width: 8),
                  Text(_tr('saved_addresses.select', 'اختيار')),
                ],
              ),
            ),
            PopupMenuItem(
              value: 'delete',
              child: Row(
                children: [
                  const Icon(
                    Icons.delete_outline,
                    size: 20,
                    color: secondaryRed,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _tr('saved_addresses.delete', 'حذف'),
                    style: const TextStyle(color: secondaryRed),
                  ),
                ],
              ),
            ),
          ],
        ),
        onTap: () {
          _selectAddress(ref, address);
          Navigator.pop(context);
        },
      ),
    );
  }

  Future<void> _addNewAddress(BuildContext context, WidgetRef ref) async {
    // Open Google Maps picker
    final location = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const GoogleMapsLocationPicker()),
    );

    if (location != null && context.mounted) {
      // Continue with address type selection (will implement in integration)
    }
  }

  void _selectAddress(WidgetRef ref, SavedAddressModel address) {
    ref.read(locationActionsProvider).selectLocation(address.location);
  }

  Future<void> _deleteAddress(
    BuildContext context,
    WidgetRef ref,
    SavedAddressModel address,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(_tr('saved_addresses.delete_confirm', 'حذف العنوان؟')),
        content: Text(
          _tr(
            'saved_addresses.delete_message',
            'هل تريد حذف "{label}"؟',
          ).replaceAll('{label}', address.label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_tr('common.cancel', 'إلغاء')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: secondaryRed),
            child: Text(_tr('saved_addresses.delete', 'حذف')),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(locationActionsProvider).deleteAddress(address.id);
    }
  }
}
