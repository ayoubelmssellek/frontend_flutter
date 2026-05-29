import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/models/location_model.dart';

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

class AddressDetailsForm extends StatefulWidget {
  final LocationModel location;
  final AddressType addressType;

  const AddressDetailsForm({
    super.key,
    required this.location,
    required this.addressType,
  });

  static Future<SavedAddressModel?> show(
    BuildContext context, {
    required LocationModel location,
    required AddressType addressType,
  }) async {
    return await showModalBottomSheet<SavedAddressModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) =>
          AddressDetailsForm(location: location, addressType: addressType),
    );
  }

  @override
  State<AddressDetailsForm> createState() => _AddressDetailsFormState();
}

class _AddressDetailsFormState extends State<AddressDetailsForm> {
  final _labelController = TextEditingController();
  final _apartmentController = TextEditingController();
  final _buildingController = TextEditingController();
  final _notesController = TextEditingController();
  final _labelFocusNode = FocusNode();

  String? _labelErrorText;

  @override
  void initState() {
    super.initState();
    // Set default label based on type
    _labelController.text = _getDefaultLabel(widget.addressType);
  }

  String _getDefaultLabel(AddressType type) {
    switch (type) {
      case AddressType.home:
        return _tr('address_type.home', 'المنزل');
      case AddressType.work:
        return _tr('address_type.work', 'العمل');
      case AddressType.gym:
        return _tr('address_type.gym', 'قاعة الرياضة');
      case AddressType.school:
        return _tr('address_type.school', 'المدرسة');
      case AddressType.other:
        return _tr('address_type.other', 'أخرى');
    }
  }

  void _saveAddress() {
    final label = _labelController.text.trim();
    if (label.isEmpty) {
      setState(() {
        _labelErrorText = _tr(
          'address_details.label_required',
          'يرجى إدخال اسم العنوان',
        );
      });
      _labelFocusNode.requestFocus();
      return;
    }

    setState(() {
      _labelErrorText = null;
    });

    final address = SavedAddressModel(
      label: label,
      type: widget.addressType,
      location: widget.location,
      apartmentFloor: _apartmentController.text.trim().isEmpty
          ? null
          : _apartmentController.text.trim(),
      buildingName: _buildingController.text.trim().isEmpty
          ? null
          : _buildingController.text.trim(),
      additionalNotes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
    );

    Navigator.pop(context, address);
  }

  @override
  void dispose() {
    _labelController.dispose();
    _apartmentController.dispose();
    _buildingController.dispose();
    _notesController.dispose();
    _labelFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 60),
      decoration: const BoxDecoration(
        color: white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _tr('address_details.title', 'تفاصيل العنوان'),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: black,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _saveAddress,
                      child: Text(
                        _tr('common.save', 'حفظ'),
                        style: const TextStyle(
                          color: secondaryRed,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // Address preview
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: primaryYellow.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: Icon(
                            SavedAddressModel(
                              label: '',
                              type: widget.addressType,
                              location: widget.location,
                            ).icon,
                            size: 20,
                            color: darkGrey,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          widget.location.fullAddress,
                          style: const TextStyle(fontSize: 13, color: greyText),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                // Label field
                TextField(
                  controller: _labelController,
                  focusNode: _labelFocusNode,
                  textInputAction: TextInputAction.next,
                  onChanged: (value) {
                    if (_labelErrorText != null && value.trim().isNotEmpty) {
                      setState(() {
                        _labelErrorText = null;
                      });
                    }
                  },
                  decoration: InputDecoration(
                    labelText: _tr('address_details.label', 'اسم العنوان'),
                    hintText: _tr(
                      'address_details.label_hint',
                      'مثال: منزلي، مكتبي',
                    ),
                    prefixIcon: const Icon(Icons.label_outline),
                    errorText: _labelErrorText,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: primaryYellow,
                        width: 2,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Apartment/Floor field
                TextField(
                  controller: _apartmentController,
                  decoration: InputDecoration(
                    labelText: _tr(
                      'address_details.apartment',
                      'الطابق / الشقة',
                    ),
                    hintText: _tr(
                      'address_details.apartment_hint',
                      'مثال: الطابق 3، شقة 12',
                    ),
                    prefixIcon: const Icon(Icons.door_front_door_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: primaryYellow,
                        width: 2,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Building name field
                TextField(
                  controller: _buildingController,
                  decoration: InputDecoration(
                    labelText: _tr('address_details.building', 'اسم العمارة'),
                    hintText: _tr(
                      'address_details.building_hint',
                      'مثال: برج النخيل',
                    ),
                    prefixIcon: const Icon(Icons.apartment_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: primaryYellow,
                        width: 2,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // Additional notes field
                TextField(
                  controller: _notesController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: _tr('address_details.notes', 'ملاحظات إضافية'),
                    hintText: _tr(
                      'address_details.notes_hint',
                      'معلومات تساعد في الوصول إليك',
                    ),
                    prefixIcon: const Icon(Icons.note_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: primaryYellow,
                        width: 2,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // Save button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _saveAddress,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: secondaryRed,
                      foregroundColor: white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      _tr('address_details.save_address', 'حفظ العنوان'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
