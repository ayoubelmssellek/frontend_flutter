import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/config/firebase_database_config.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_cancel_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/location/address_selection_sheet.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/location/google_maps_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:food_app/pages/cart/cart_checkout_nav.dart';
import 'package:food_app/pages/cart/services/cart_service.dart';
import 'package:food_app/providers/cart/cart_provider.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/utils/product_pricing.dart';
import 'package:food_app/utils/store_navigation_helper.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';

enum _DeliverTo { myself, someoneElse }

class CreateServiceRequestPage extends ConsumerStatefulWidget {
  const CreateServiceRequestPage({
    super.key,
    this.weighableCartItems,
  });

  /// When set, this is a "buy by kg from cart" request — not freeform errand.
  final List<Map<String, dynamic>>? weighableCartItems;

  @override
  ConsumerState<CreateServiceRequestPage> createState() =>
      _CreateServiceRequestPageState();
}

class _CreateServiceRequestPageState
    extends ConsumerState<CreateServiceRequestPage> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  final _recipientCtrl = TextEditingController();
  final _recipientPhoneCtrl = TextEditingController();

  bool _submitting = false;
  _DeliverTo _deliverTo = _DeliverTo.myself;
  LocationModel? _pickedLocation;
  SavedAddressModel? _pickedSaved;
  String? _locationError;
  final _imagePicker = ImagePicker();
  final List<File> _photos = [];
  static const _maxPhotos = 5;
  bool _openingStore = false;

  /// Live cart weighables (disk-backed). Falls back to nav snapshot until hydrate.
  List<Map<String, dynamic>> _weighablesFrom(CartService cart) {
    final live = cart.variablePriceItems;
    if (live.isNotEmpty) return live;
    final seed = widget.weighableCartItems;
    if (seed != null && seed.isNotEmpty && !cart.isInitialized) {
      return List<Map<String, dynamic>>.from(seed);
    }
    return live;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(ref.read(cartServiceProvider).ensureInitialized());
    });
  }

  Future<void> _openWeighableStore() async {
    if (_openingStore) return;
    setState(() => _openingStore = true);
    try {
      final cart = ref.read(cartServiceProvider);
      await cart.ensureInitialized();
      if (!mounted) return;
      final fromCart = _weighablesFrom(cart)
          .map((e) => int.tryParse(e['business_owner_id']?.toString() ?? ''))
          .whereType<int>()
          .where((id) => id > 0)
          .toList();
      if (fromCart.isNotEmpty) {
        await openStoreProfileById(
          context: context,
          ref: ref,
          storeId: fromCart.first,
        );
        return;
      }

      final result =
          await ref.read(authRepositoryProvider).getWeighableStore();
      if (!mounted) return;
      if (result['success'] == true && result['data'] is Map) {
        final shop = Shop.fromJson(
          Map<String, dynamic>.from(result['data'] as Map),
        );
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RestaurantProfile(shop: shop, business: null),
          ),
        );
        return;
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr(
              'weighable_store_unavailable',
              'No weighable-products store found right now',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _openingStore = false);
    }
  }

  @override
  void dispose() {
    _descriptionCtrl.dispose();
    _noteCtrl.dispose();
    _recipientCtrl.dispose();
    _recipientPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickOnMap() async {
    final initial = _pickedLocation ??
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
      _pickedLocation = selected;
      _pickedSaved = null;
      _locationError = null;
    });
  }

  Future<void> _pickSavedAddress() async {
    final saved = await AddressSelectionSheet.show(context);
    if (!mounted || saved == null) return;
    setState(() {
      _pickedLocation = saved.location;
      _pickedSaved = saved;
      _locationError = null;
    });
  }

  String? _composeLocationNotes() {
    final parts = <String>[];
    if (_deliverTo == _DeliverTo.someoneElse) {
      final name = _recipientCtrl.text.trim();
      final phone = _recipientPhoneCtrl.text.trim();
      parts.add(
        name.isNotEmpty
            ? 'Gift / deliver to: $name'
            : 'Gift / deliver to someone else',
      );
      if (phone.isNotEmpty) {
        parts.add('Recipient phone: $phone');
      }
    }
    final savedNotes = _pickedSaved?.additionalNotes?.trim();
    if (savedNotes != null && savedNotes.isNotEmpty) {
      parts.add(savedNotes);
    }
    if (parts.isEmpty) return null;
    return parts.join('\n');
  }

  bool _isValidRecipientPhone(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    // Local 06/07… (10) or with country 212… (12) or international 9–15 digits.
    return digits.length >= 9 && digits.length <= 15;
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_photos.length >= _maxPhotos) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(srTr('photos_max', 'You can add up to 5 photos')),
        ),
      );
      return;
    }
    try {
      final image = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 82,
      );
      if (image == null || !mounted) return;
      setState(() => _photos.add(File(image.path)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr('photo_upload_failed', 'Could not upload photo'),
          ),
        ),
      );
    }
  }

  void _showPhotoSourceSheet() {
    if (_photos.length >= _maxPhotos) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(srTr('photos_max', 'You can add up to 5 photos')),
        ),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(srTr('photo_camera', 'Camera')),
              onTap: () {
                Navigator.pop(ctx);
                _pickPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(srTr('photo_gallery', 'Gallery')),
              onTap: () {
                Navigator.pop(ctx);
                _pickPhoto(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit() async {
    if (_submitting) return;

    if (!ref.read(authStateProvider)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr(
              'login_to_send_request',
              'Log in to send your request to drivers',
            ),
          ),
        ),
      );
      await Navigator.push<void>(
        context,
        MaterialPageRoute<void>(builder: (_) => const LoginPage()),
      );
      return;
    }

    final formOk = _formKey.currentState?.validate() ?? false;
    if (_pickedLocation == null) {
      setState(
        () => _locationError =
            srTr('choose_location_error', 'Choose a delivery location'),
      );
    }
    if (!formOk || _pickedLocation == null) return;

    if (_deliverTo == _DeliverTo.someoneElse &&
        _recipientCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(srTr('recipient_required', 'Who should receive it?')),
        ),
      );
      return;
    }
    if (_deliverTo == _DeliverTo.someoneElse &&
        !_isValidRecipientPhone(_recipientPhoneCtrl.text)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr('recipient_phone_required', 'Enter the recipient phone number'),
          ),
        ),
      );
      return;
    }

    final location = _pickedLocation!;
    var addressFull = location.address.trim();
    if (addressFull.isEmpty) {
      addressFull = location.fullAddress.trim();
    }
    if (addressFull.isEmpty) {
      addressFull =
          'GPS ${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}';
    }

    setState(() => _submitting = true);
    final repo = ref.read(serviceRequestRepositoryProvider);
    final locationNotes = _composeLocationNotes();
    final building = _pickedSaved?.buildingName?.trim();
    final floor = _pickedSaved?.apartmentFloor?.trim();

    final photoPaths = <String>[];
    for (final file in _photos) {
      final uploaded = await repo.uploadPhoto(file);
      final path = uploaded['path']?.toString();
      if (uploaded['success'] != true || path == null || path.isEmpty) {
        if (!mounted) return;
        setState(() => _submitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              srTr('photo_upload_failed', 'Could not upload photo'),
            ),
          ),
        );
        return;
      }
      photoPaths.add(path);
    }

    final cart = ref.read(cartServiceProvider);
    await cart.ensureInitialized();
    if (!mounted) return;
    final weighables =
        List<Map<String, dynamic>>.from(_weighablesFrom(cart));
    final isWeighableFlow = weighables.isNotEmpty;

    final description = isWeighableFlow
        ? () {
            final base = buildWeighableRequestDescription(weighables);
            final note = _noteCtrl.text.trim();
            if (note.isEmpty) return base;
            return '$base\n\n${srTr('weighable_desc_note', 'Note: {note}', namedArgs: {'note': note})}';
          }()
        : _descriptionCtrl.text.trim();

    if (!isWeighableFlow && description.length < 10) {
      if (mounted) setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            srTr(
              'what_needed_min',
              'Please write at least 10 characters',
            ),
          ),
        ),
      );
      return;
    }

    final result = await repo.create({
      'description': description,
      'latitude': location.latitude,
      'longitude': location.longitude,
      'address_full': addressFull,
      if (building != null && building.isNotEmpty) 'building_name': building,
      if (floor != null && floor.isNotEmpty) 'floor': floor,
      if (locationNotes != null && locationNotes.isNotEmpty)
        'location_notes': locationNotes,
      if (_deliverTo == _DeliverTo.someoneElse) 'is_gift': true,
      if (photoPaths.isNotEmpty) 'photos': photoPaths,
      if (isWeighableFlow)
        'items': weighables.map((item) {
          final qty = int.tryParse(item['quantity']?.toString() ?? '1') ?? 1;
          final unit = (item['unit']?.toString().trim().isNotEmpty == true)
              ? item['unit'].toString().trim()
              : 'kg';
          return {
            'product_id':
                int.tryParse(item['id']?.toString() ?? '') ?? null,
            'name': item['product_name']?.toString() ??
                item['name']?.toString() ??
                'Item',
            'qty': qty,
            'unit': unit,
            'image': item['image']?.toString() ??
                item['product_image']?.toString(),
            'store': item['restaurantName']?.toString(),
          };
        }).toList(),
    });

    if (!mounted) return;
    setState(() => _submitting = false);

    if (result['success'] == true && result['request'] is ServiceRequestModel) {
      if (isWeighableFlow) {
        final keys = weighables
            .map((e) => e['unique_key']?.toString() ?? '')
            .where((k) => k.isNotEmpty);
        await ref.read(cartServiceProvider).removeKeys(keys);
      }
      if (!mounted) return;
      final req = result['request'] as ServiceRequestModel;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ServiceRequestWaitingPage(request: req),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['error_key']?.toString() ??
                srTr('create_failed', 'Could not create request'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Touch cart so weighable items rebuild when disk hydrate finishes.
    final cart = ref.watch(cartServiceProvider);
    final weighables = _weighablesFrom(cart);
    final isWeighableFlow = weighables.isNotEmpty;

    final savedCount =
        ref.watch(savedAddressesProvider).valueOrNull?.length ?? 0;
    final hasLocation = _pickedLocation != null;
    final addressLabel = !hasLocation
        ? srTr('no_location', 'No location selected')
        : (_pickedSaved != null
            ? _pickedSaved!.fullAddress
            : (_pickedLocation!.address.trim().isNotEmpty
                ? _pickedLocation!.address
                : _pickedLocation!.fullAddress));

    return Directionality(
      textDirection: srTextDirection(context),
      child: Scaffold(
        backgroundColor: AppColors.cream,
        appBar: AppBar(
          backgroundColor: AppColors.appBar,
          foregroundColor: AppColors.onAppBar,
          title: Text(srTr('create_title', 'Request something')),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                isWeighableFlow
                    ? srTr(
                        'weighable_with_items_intro',
                        'These cart items have no fixed price. Request a driver service with them — price is agreed in chat after weighing.',
                      )
                    : srTr(
                        'create_intro',
                        'Describe what you need, then pick where to deliver — same as checkout.',
                      ),
                textAlign: TextAlign.start,
                style: const TextStyle(color: AppColors.body, height: 1.4),
              ),
              if (!isWeighableFlow) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _openingStore ? null : _openWeighableStore,
                  icon: _openingStore
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.storefront_outlined, size: 18),
                  label: Text(
                    srTr(
                      'browse_weighable_store',
                      'Browse weighable products store',
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: BorderSide(
                      color: AppColors.primary.withValues(alpha: 0.55),
                    ),
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
              if (isWeighableFlow) ...[
                const SizedBox(height: 16),
                Text(
                  srTr('weighable_items_heading', 'Items to buy'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                for (final item in weighables) ...[
                  _WeighableCartTile(item: item),
                  const SizedBox(height: 8),
                ],
                TextButton(
                  onPressed: _openingStore ? null : _openWeighableStore,
                  child: Text(
                    srTr('add_more_from_store', 'Add more from store'),
                  ),
                ),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _noteCtrl,
                  maxLines: 2,
                  maxLength: 300,
                  textAlign: TextAlign.start,
                  textDirection: srTextDirection(context),
                  decoration: InputDecoration(
                    labelText: srTr(
                      'weighable_note_optional',
                      'Note for driver (optional)',
                    ),
                    hintText: srTr(
                      'weighable_note_hint',
                      'e.g. Prefer ripe ones, from the market near …',
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    alignLabelWithHint: true,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                srTr('who_for', 'Who is this for?'),
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _DeliverChip(
                      selected: _deliverTo == _DeliverTo.myself,
                      icon: Icons.person_outline,
                      label: srTr('for_me', 'For me'),
                      onTap: () =>
                          setState(() => _deliverTo = _DeliverTo.myself),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DeliverChip(
                      selected: _deliverTo == _DeliverTo.someoneElse,
                      icon: Icons.card_giftcard_outlined,
                      label: srTr('gift_someone', 'Gift / someone else'),
                      onTap: () => setState(
                        () => _deliverTo = _DeliverTo.someoneElse,
                      ),
                    ),
                  ),
                ],
              ),
              if (_deliverTo == _DeliverTo.someoneElse) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _recipientCtrl,
                  textAlign: TextAlign.start,
                  textDirection: srTextDirection(context),
                  decoration: InputDecoration(
                    labelText: srTr('recipient_name', 'Recipient name'),
                    hintText: srTr('recipient_hint', 'e.g. Amina'),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                  validator: (v) {
                    if (_deliverTo != _DeliverTo.someoneElse) return null;
                    if (v == null || v.trim().isEmpty) {
                      return srTr(
                        'recipient_required',
                        'Who should receive it?',
                      );
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _recipientPhoneCtrl,
                  keyboardType: TextInputType.phone,
                  textAlign: TextAlign.start,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(
                    labelText: srTr('recipient_phone', 'Recipient phone'),
                    hintText: srTr('recipient_phone_hint', '06XXXXXXXX'),
                    filled: true,
                    fillColor: Colors.white,
                    helperText: srTr(
                      'recipient_phone_helper',
                      'Driver needs this to reach the recipient',
                    ),
                  ),
                  validator: (v) {
                    if (_deliverTo != _DeliverTo.someoneElse) return null;
                    if (!_isValidRecipientPhone(v ?? '')) {
                      return srTr(
                        'recipient_phone_required',
                        'Enter the recipient phone number',
                      );
                    }
                    return null;
                  },
                ),
              ],
              const SizedBox(height: 20),
              Text(
                srTr('delivery_location', 'Delivery location'),
                textAlign: TextAlign.start,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _locationError != null
                        ? AppColors.primary
                        : AppColors.hairlineSoft,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          hasLocation
                              ? Icons.place
                              : Icons.place_outlined,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                hasLocation
                                    ? (_pickedSaved?.label ??
                                        srTr(
                                          'selected_location',
                                          'Selected location',
                                        ))
                                    : srTr(
                                        'choose_location',
                                        'Choose where to deliver',
                                      ),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                addressLabel,
                                textAlign: TextAlign.start,
                                textDirection: srTextDirection(context),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: hasLocation
                                      ? AppColors.body
                                      : AppColors.muted,
                                ),
                              ),
                              if (_deliverTo == _DeliverTo.someoneElse) ...[
                                const SizedBox(height: 4),
                                Text(
                                  srTr(
                                    'gift_location_hint',
                                    'Pick their address (gift drop-off).',
                                  ),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _pickOnMap,
                            icon: const Icon(Icons.edit_location_alt, size: 16),
                            label: Text(
                              hasLocation
                                  ? srTr('change', 'Change')
                                  : srTr('new_on_map', 'New on map'),
                              style: const TextStyle(fontSize: 13),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: BorderSide(
                                color: AppColors.primary.withValues(alpha: 0.5),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                savedCount == 0 ? null : _pickSavedAddress,
                            icon: const Icon(Icons.bookmark_border, size: 16),
                            label: Text(
                              srTr(
                                'saved',
                                'Saved ({count})',
                                namedArgs: {'count': '$savedCount'},
                              ),
                              style: const TextStyle(fontSize: 13),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.appBar,
                              disabledForegroundColor:
                                  AppColors.muted.withValues(alpha: 0.5),
                              side: BorderSide(
                                color: savedCount == 0
                                    ? AppColors.muted.withValues(alpha: 0.3)
                                    : AppColors.appBar.withValues(alpha: 0.6),
                              ),
                              padding:
                                  const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_locationError != null) ...[
                const SizedBox(height: 6),
                Text(
                  _locationError!,
                  style: const TextStyle(color: AppColors.primary, fontSize: 12),
                ),
              ],
              const SizedBox(height: 16),
              if (!isWeighableFlow)
                TextFormField(
                  controller: _descriptionCtrl,
                  maxLines: 5,
                  maxLength: 2000,
                  textAlign: TextAlign.start,
                  textDirection: srTextDirection(context),
                  decoration: InputDecoration(
                    labelText: srTr('what_needed', 'What do you need?'),
                    hintText: srTr(
                      'what_needed_hint',
                      'e.g. Buy flowers and deliver as a gift to this address…',
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    alignLabelWithHint: true,
                  ),
                  validator: (v) {
                    if (isWeighableFlow) return null;
                    if (v == null || v.trim().length < 10) {
                      return srTr(
                        'what_needed_min',
                        'Please write at least 10 characters',
                      );
                    }
                    return null;
                  },
                ),
              if (!isWeighableFlow) const SizedBox(height: 16),
              Text(
                srTr('add_photos', 'Photos (optional)'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isWeighableFlow
                    ? srTr(
                        'weighable_photos_hint',
                        'Optional — e.g. a photo of the produce counter or what you want.',
                      )
                    : srTr(
                        'photos_hint',
                        'Add up to 5 photos so the driver sees what you need.',
                      ),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 88,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (var i = 0; i < _photos.length; i++)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(
                                _photos[i],
                                width: 88,
                                height: 88,
                                fit: BoxFit.cover,
                              ),
                            ),
                            Positioned(
                              top: -6,
                              right: -6,
                              child: Material(
                                color: Colors.black87,
                                shape: const CircleBorder(),
                                child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: () =>
                                      setState(() => _photos.removeAt(i)),
                                  child: const Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Icon(
                                      Icons.close,
                                      size: 14,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_photos.length < _maxPhotos)
                      InkWell(
                        onTap: _showPhotoSourceSheet,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 88,
                          height: 88,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.hairline),
                          ),
                          child: const Icon(
                            Icons.add_a_photo_outlined,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.primaryDisabled,
                    disabledForegroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          isWeighableFlow
                              ? srTr(
                                  'request_service_with_items',
                                  'Request service with these items',
                                )
                              : srTr('send_to_drivers', 'Send to drivers'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeighableCartTile extends StatelessWidget {
  const _WeighableCartTile({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final name =
        item['product_name']?.toString() ?? item['name']?.toString() ?? 'Item';
    final qty = int.tryParse(item['quantity']?.toString() ?? '1') ?? 1;
    final store = item['restaurantName']?.toString().trim() ?? '';
    final image = item['image']?.toString() ?? '';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 52,
              height: 52,
              child: image.trim().isEmpty
                  ? ColoredBox(
                      color: AppColors.primary.withValues(alpha: 0.08),
                      child: const Icon(Icons.scale, color: AppColors.primary),
                    )
                  : Image.network(
                      ImageHelper.getImageUrl(image),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => ColoredBox(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        child: const Icon(
                          Icons.scale,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formatProductAmount(qty, item),
                  style: const TextStyle(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (store.isNotEmpty)
                  Text(
                    store,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            variablePriceLabel(unit: productUnit(item)),
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _DeliverChip extends StatelessWidget {
  const _DeliverChip({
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
      color: selected ? AppColors.primary.withValues(alpha: 0.1) : Colors.white,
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
                  ? AppColors.primary
                  : AppColors.muted.withValues(alpha: 0.35),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(
                icon,
                color: selected ? AppColors.primary : AppColors.muted,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: selected ? AppColors.primary : AppColors.body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ServiceRequestWaitingPage extends ConsumerStatefulWidget {
  const ServiceRequestWaitingPage({super.key, required this.request});

  final ServiceRequestModel request;

  @override
  ConsumerState<ServiceRequestWaitingPage> createState() =>
      _ServiceRequestWaitingPageState();
}

class _ServiceRequestWaitingPageState
    extends ConsumerState<ServiceRequestWaitingPage>
    with SingleTickerProviderStateMixin {
  late ServiceRequestModel _request;
  bool _active = true;
  bool _openingChat = false;
  bool _cancelledFromRtdb = false;
  late final AnimationController _pulse;
  StreamSubscription<DatabaseEvent>? _rtdbSub;
  StreamSubscription<RemoteMessage>? _fcmSub;
  Timer? _apiFallbackTimer;

  @override
  void initState() {
    super.initState();
    _request = widget.request;
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_startRealtimeWait());
    });
  }

  void _startApiFallback() {
    if (_apiFallbackTimer != null || !_active) return;
    _apiFallbackTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!_active || !mounted) {
        _stopApiFallback();
        return;
      }
      unawaited(_fetchAndOpenChat(onlyIfReady: true));
    });
  }

  void _stopApiFallback() {
    _apiFallbackTimer?.cancel();
    _apiFallbackTimer = null;
  }

  Future<void> _startRealtimeWait() async {
    if (!_active || !mounted) return;

    // FCM backup if RTDB is delayed / offline for this device.
    _fcmSub = FirebaseMessaging.onMessage.listen((msg) {
      final type = msg.data['type']?.toString();
      if (type == 'service_request_claimed' ||
          type == 'service_request_quoted' ||
          type == 'service_request_accepted') {
        unawaited(_fetchAndOpenChat());
      }
    });

    final authed = await _ensureFirebaseAuth();
    if (!_active || !mounted) return;
    if (!authed) {
      // Firebase unavailable → last resort API poll.
      _startApiFallback();
      return;
    }

    try {
      final eventsRef = FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: FirebaseDatabaseConfig.databaseUrl,
      ).ref('service_request_open_events/${_request.id}');

      _rtdbSub = eventsRef.onValue.listen(
        (event) {
          // RTDB is alive — do not hammer MySQL.
          _stopApiFallback();
          final value = event.snapshot.value;
          if (value is! Map) return;
          _handleOpenEvent(Map<Object?, Object?>.from(value));
        },
        onError: (_) {
          // Firebase down → last resort API poll.
          _startApiFallback();
        },
      );
    } catch (_) {
      _startApiFallback();
    }
  }

  Future<bool> _ensureFirebaseAuth() async {
    try {
      final current = FirebaseAuth.instance.currentUser;
      if (current != null && !current.isAnonymous) return true;

      final creds = await ref
          .read(serviceRequestRepositoryProvider)
          .fetchFirebaseCustomToken();
      final token = creds?['token']?.toString().trim() ?? '';
      if (token.isNotEmpty) {
        await FirebaseAuth.instance.signInWithCustomToken(token);
        return FirebaseAuth.instance.currentUser != null;
      }

      if (FirebaseAuth.instance.currentUser == null) {
        await FirebaseAuth.instance.signInAnonymously();
      }
      return FirebaseAuth.instance.currentUser != null;
    } catch (_) {
      return FirebaseAuth.instance.currentUser != null;
    }
  }

  void _handleOpenEvent(Map<Object?, Object?> raw) {
    if (!_active || _openingChat) return;
    final status = '${raw['status'] ?? ''}'.toLowerCase();
    final action = '${raw['action'] ?? ''}'.toLowerCase();

    if (status == 'cancelled' ||
        (action == 'remove_open' && status == 'cancelled')) {
      if (!mounted) return;
      setState(() => _cancelledFromRtdb = true);
      _active = false;
      _stopApiFallback();
      return;
    }

    final claimed = status == 'claimed' ||
        status == 'quoted' ||
        status == 'accepted' ||
        (action == 'remove_open' && status == 'claimed');
    if (claimed) {
      unawaited(_fetchAndOpenChat());
    }
  }

  Future<void> _fetchAndOpenChat({bool onlyIfReady = false}) async {
    if (!_active || _openingChat) return;
    _openingChat = true;
    try {
      final result =
          await ref.read(serviceRequestRepositoryProvider).show(_request.id);
      if (!mounted || !_active) return;
      if (result['success'] != true ||
          result['request'] is! ServiceRequestModel) {
        _openingChat = false;
        return;
      }
      final next = result['request'] as ServiceRequestModel;
      setState(() => _request = next);

      if (next.isCancelled) {
        _active = false;
        _cancelledFromRtdb = true;
        _stopApiFallback();
        return;
      }

      final ready = next.canChat ||
          next.isClaimed ||
          next.isQuoted ||
          next.isAccepted;
      if (!ready) {
        if (!onlyIfReady) {
          // Event said claimed but API not ready yet — retry once shortly.
          await Future<void>.delayed(const Duration(milliseconds: 800));
          if (!mounted || !_active) return;
          _openingChat = false;
          await _fetchAndOpenChat(onlyIfReady: true);
          return;
        }
        _openingChat = false;
        return;
      }

      _active = false;
      _stopApiFallback();
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ServiceRequestChatPage(
            requestId: next.id,
            isDriver: false,
            initialRequest: next,
          ),
        ),
      );
    } catch (_) {
      _openingChat = false;
    }
  }

  Future<void> _openCancelPage() async {
    final cancelled = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceRequestCancelPage(request: _request),
      ),
    );
    if (!mounted) return;
    if (cancelled == true) {
      _active = false;
      _stopApiFallback();
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _active = false;
    _stopApiFallback();
    _rtdbSub?.cancel();
    _fcmSub?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cancelled = _cancelledFromRtdb || _request.isCancelled;
    final address = (_request.addressApprox ?? _request.addressFull ?? '')
        .trim();

    return Directionality(
      textDirection: srTextDirection(context),
      child: Scaffold(
        backgroundColor: AppColors.cream,
        appBar: AppBar(
          backgroundColor: AppColors.appBar,
          foregroundColor: AppColors.onAppBar,
          // Match grocery order help: corner icon → reasons page.
          leading: IconButton(
            tooltip: srTr('cancel_request', 'Cancel request'),
            icon: const Icon(Icons.help_outline_rounded),
            onPressed: cancelled ? null : _openCancelPage,
          ),
          title: Text(srTr('finding_driver', 'Finding a driver')),
          actions: [
            IconButton(
              tooltip: srTr('back', 'Back'),
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              children: [
                const SizedBox(height: 12),
                ScaleTransition(
                  scale: Tween<double>(begin: 0.94, end: 1.06).animate(
                    CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
                  ),
                  child: Container(
                    width: 96,
                    height: 96,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      cancelled
                          ? Icons.cancel_outlined
                          : Icons.delivery_dining_rounded,
                      size: 48,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                Text(
                  cancelled
                      ? srTr('request_cancelled', 'This request was cancelled')
                      : srTr(
                          'waiting_accept',
                          'Waiting for a driver to accept…',
                        ),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    height: 1.25,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (!cancelled) ...[
                  const SizedBox(height: 12),
                  Text(
                    srTr(
                      'waiting_hint',
                      'Nearby drivers were notified. You will open chat as soon as one accepts.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.body,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.hairlineSoft),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        srTr('waiting_your_request', 'Your request'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.muted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _request.description,
                        textAlign: TextAlign.start,
                        textDirection: srTextDirection(context),
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      if (address.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.place_outlined,
                              size: 18,
                              color: AppColors.primary,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                address,
                                textAlign: TextAlign.start,
                                style: const TextStyle(
                                  fontSize: 13,
                                  height: 1.35,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const Spacer(),
                if (cancelled)
                  Text(
                    srTr('request_cancelled', 'This request was cancelled'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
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
