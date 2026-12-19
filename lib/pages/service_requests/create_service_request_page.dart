import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/config/firebase_database_config.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/models/location_model.dart';
import 'package:food_app/models/saved_address_model.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_cancel_page.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/providers/chat_unread_provider.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/location/address_selection_sheet.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/keyboard_dismiss.dart';
import 'package:food_app/widgets/location/google_maps_picker.dart';
import 'package:food_app/widgets/service_requests/handling_label_chips.dart';
import 'package:food_app/widgets/service_requests/peer_avatar.dart';
import 'package:image_picker/image_picker.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/providers/auth_providers.dart';

enum _DeliverTo { myself, someoneElse }

class CreateServiceRequestPage extends ConsumerStatefulWidget {
  const CreateServiceRequestPage({super.key});

  @override
  ConsumerState<CreateServiceRequestPage> createState() =>
      _CreateServiceRequestPageState();
}

class _CreateServiceRequestPageState
    extends ConsumerState<CreateServiceRequestPage> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _recipientCtrl = TextEditingController();
  final _recipientPhoneCtrl = TextEditingController();

  bool _submitting = false;
  bool _feeLoading = false;
  bool _customPrice = false;
  static const List<int> _pricePresets = [5, 10, 15];
  double? _deliveryFee;
  double? _serviceFee;
  int _feeToken = 0;
  _DeliverTo _deliverTo = _DeliverTo.myself;
  // From (pickup)
  LocationModel? _fromLocation;
  SavedAddressModel? _fromSaved;
  String? _fromError;
  // To (drop-off)
  LocationModel? _toLocation;
  SavedAddressModel? _toSaved;
  String? _toError;
  final _imagePicker = ImagePicker();
  final List<File> _photos = [];
  static const _maxPhotos = 5;
  List<ServiceRequestHandlingLabel> _handlingOptions = const [];
  final Set<int> _selectedHandlingIds = {};

  double get _selectedHandlingFee {
    var sum = 0.0;
    for (final label in _handlingOptions) {
      if (_selectedHandlingIds.contains(label.id) && label.fee > 0) {
        sum += label.fee;
      }
    }
    return sum;
  }

  double? _parseOfferPrice(String raw) {
    final cleaned = raw.trim().replaceAll(',', '.');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  int? get _selectedPreset {
    if (_customPrice) return null;
    final price = _parseOfferPrice(_priceCtrl.text);
    if (price == null || price != price.roundToDouble()) return null;
    final whole = price.round();
    return _pricePresets.contains(whole) ? whole : null;
  }

  void _selectPreset(int amount) {
    if (_selectedPreset == amount) {
      setState(() => _customPrice = false);
      _priceCtrl.clear();
      return;
    }
    setState(() => _customPrice = false);
    if (_priceCtrl.text != '$amount') {
      _priceCtrl.text = '$amount';
    }
  }

  void _selectCustomPrice() {
    if (_customPrice) {
      setState(() => _customPrice = false);
      _priceCtrl.clear();
      return;
    }
    final current = _parseOfferPrice(_priceCtrl.text);
    final isPreset = current != null &&
        current == current.roundToDouble() &&
        _pricePresets.contains(current.round());
    setState(() {
      _customPrice = true;
      if (isPreset) _priceCtrl.clear();
    });
  }

  @override
  void initState() {
    super.initState();
    _priceCtrl.addListener(_onPriceChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadHandlingLabels());
  }

  Future<void> _loadHandlingLabels() async {
    if (!mounted) return;
    final language = context.locale.languageCode;
    final labels = await ref
        .read(serviceRequestRepositoryProvider)
        .handlingLabels(languageCode: language);
    if (!mounted) return;
    setState(() => _handlingOptions = labels);
  }

  void _onPriceChanged() {
    if (mounted) setState(() {});
  }

  void _toggleHandlingLabel(int id) {
    setState(() {
      if (_selectedHandlingIds.contains(id)) {
        _selectedHandlingIds.clear();
      } else {
        _selectedHandlingIds
          ..clear()
          ..add(id);
      }
    });
  }

  Future<void> _refreshTripFee() async {
    final from = _fromLocation;
    final to = _toLocation;
    if (from == null || to == null) {
      if (!mounted) return;
      setState(() {
        _feeLoading = false;
        _deliveryFee = null;
        _serviceFee = null;
      });
      return;
    }
    final token = ++_feeToken;
    setState(() => _feeLoading = true);
    final result =
        await ref.read(serviceRequestRepositoryProvider).tripFeePreview(
              pickupLatitude: from.latitude,
              pickupLongitude: from.longitude,
              latitude: to.latitude,
              longitude: to.longitude,
            );
    if (!mounted || token != _feeToken) return;
    setState(() {
      _feeLoading = false;
      if (result['success'] == true) {
        _deliveryFee = (result['delivery_fee'] as num?)?.toDouble();
        _serviceFee = (result['service_fee'] as num?)?.toDouble();
      }
    });
  }

  @override
  void dispose() {
    _priceCtrl.removeListener(_onPriceChanged);
    _descriptionCtrl.dispose();
    _priceCtrl.dispose();
    _recipientCtrl.dispose();
    _recipientPhoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickOnMap({required bool isFrom}) async {
    final current = isFrom ? _fromLocation : _toLocation;
    final initial = current ??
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
      if (isFrom) {
        _fromLocation = selected;
        _fromSaved = null;
        _fromError = null;
      } else {
        _toLocation = selected;
        _toSaved = null;
        _toError = null;
      }
    });
    unawaited(_refreshTripFee());
  }

  Future<void> _pickSavedAddress({required bool isFrom}) async {
    final current = isFrom ? _fromLocation : _toLocation;
    final savedCurrent = isFrom ? _fromSaved : _toSaved;
    final saved = await AddressSelectionSheet.show(
      context,
      currentLocation: current,
      currentSavedAddressId: savedCurrent?.id,
      matchGlobalSelectedLocation: false,
    );
    if (!mounted || saved == null) return;
    setState(() {
      if (isFrom) {
        _fromLocation = saved.location;
        _fromSaved = saved;
        _fromError = null;
      } else {
        _toLocation = saved.location;
        _toSaved = saved;
        _toError = null;
      }
    });
    unawaited(_refreshTripFee());
  }

  String _addressFullFor(LocationModel location) {
    var addressFull = location.address.trim();
    if (addressFull.isEmpty) {
      addressFull = location.fullAddress.trim();
    }
    if (addressFull.isEmpty) {
      addressFull =
          'GPS ${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}';
    }
    return addressFull;
  }

  String? _notesFor(SavedAddressModel? saved) {
    final savedNotes = saved?.additionalNotes?.trim();
    if (savedNotes != null && savedNotes.isNotEmpty) return savedNotes;
    return null;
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
    var locationOk = true;
    if (_fromLocation == null) {
      setState(
        () => _fromError =
            srTr('choose_from_error', 'Choose a From (pickup) location'),
      );
      locationOk = false;
    }
    if (_toLocation == null) {
      setState(
        () => _toError =
            srTr('choose_to_error', 'Choose a To (delivery) location'),
      );
      locationOk = false;
    }
    if (!formOk || !locationOk) return;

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

    final from = _fromLocation!;
    final to = _toLocation!;
    final fromAddressFull = _addressFullFor(from);
    final toAddressFull = _addressFullFor(to);

    setState(() => _submitting = true);
    final repo = ref.read(serviceRequestRepositoryProvider);
    final fromNotes = _notesFor(_fromSaved);
    final toNotes = _notesFor(_toSaved);
    final fromBuilding = _fromSaved?.buildingName?.trim();
    final fromFloor = _fromSaved?.apartmentFloor?.trim();
    final toBuilding = _toSaved?.buildingName?.trim();
    final toFloor = _toSaved?.apartmentFloor?.trim();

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

    final price = _parseOfferPrice(_priceCtrl.text);

    final description = _descriptionCtrl.text.trim();
    if (description.length < 10) {
      if (!mounted) return;
      setState(() => _submitting = false);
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
      if (_selectedHandlingIds.isNotEmpty)
        'handling_label_ids': _selectedHandlingIds.toList(),
      if (price != null && price >= 1) 'client_offer_amount': price,
      'latitude': to.latitude,
      'longitude': to.longitude,
      'address_full': toAddressFull,
      if (toBuilding != null && toBuilding.isNotEmpty) 'building_name': toBuilding,
      if (toFloor != null && toFloor.isNotEmpty) 'floor': toFloor,
      if (toNotes != null && toNotes.isNotEmpty) 'location_notes': toNotes,
      'pickup_latitude': from.latitude,
      'pickup_longitude': from.longitude,
      'pickup_address_full': fromAddressFull,
      if (fromBuilding != null && fromBuilding.isNotEmpty)
        'pickup_building_name': fromBuilding,
      if (fromFloor != null && fromFloor.isNotEmpty) 'pickup_floor': fromFloor,
      if (fromNotes != null && fromNotes.isNotEmpty)
        'pickup_location_notes': fromNotes,
      if (_deliverTo == _DeliverTo.someoneElse) ...{
        'is_gift': true,
        'recipient_name': _recipientCtrl.text.trim(),
        'recipient_phone': _recipientPhoneCtrl.text.trim(),
      },
      if (photoPaths.isNotEmpty) 'photos': photoPaths,
    });

    if (!mounted) return;

    if (result['success'] == true && result['request'] is ServiceRequestModel) {
      final req = result['request'] as ServiceRequestModel;
      FocusManager.instance.primaryFocus?.unfocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(ref.read(clientServiceRequestsProvider.notifier).upsert(req));
        unawaited(
          ref.read(chatUnreadProvider.notifier).markServiceRequest(req.id),
        );
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => ServiceRequestWaitingPage(request: req),
          ),
        );
      });
      return;
    }

    setState(() => _submitting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result['error_key']?.toString() ??
              srTr('create_failed', 'Could not create request'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final savedCount =
        ref.watch(savedAddressesProvider).valueOrNull?.length ?? 0;

    return Directionality(
      textDirection: srTextDirection(context),
      child: KeyboardDismissOnTap(
      child: Scaffold(
        backgroundColor: AppColors.cream,
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          backgroundColor: AppColors.appBar,
          foregroundColor: AppColors.onAppBar,
          title: Text(srTr('create_title', 'Request something')),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                srTr(
                  'create_intro',
                  'Describe what you need, then set From and To — delivery fee uses the trip between them.',
                ),
                textAlign: TextAlign.start,
                style: const TextStyle(color: AppColors.body, height: 1.4),
              ),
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
                      icon: Icons.person_add_alt_1_outlined,
                      label: srTr('gift_someone', 'Someone else'),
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
              _LocationPickerCard(
                title: srTr('from_location', 'From'),
                emptyHint: srTr('choose_from', 'Where should the driver start?'),
                giftHint: _deliverTo == _DeliverTo.someoneElse
                    ? srTr(
                        'from_location_hint',
                        'Pickup / start of the trip (shop, market, …).',
                      )
                    : null,
                location: _fromLocation,
                saved: _fromSaved,
                error: _fromError,
                savedCount: savedCount,
                onPickMap: () => _pickOnMap(isFrom: true),
                onPickSaved: () => _pickSavedAddress(isFrom: true),
              ),
              const SizedBox(height: 14),
              _LocationPickerCard(
                title: srTr('to_location', 'To'),
                emptyHint: srTr('choose_to', 'Choose where to deliver'),
                giftHint: _deliverTo == _DeliverTo.someoneElse
                    ? srTr(
                        'gift_location_hint',
                        'Only their delivery address is required.',
                      )
                    : null,
                location: _toLocation,
                saved: _toSaved,
                error: _toError,
                savedCount: savedCount,
                onPickMap: () => _pickOnMap(isFrom: false),
                onPickSaved: () => _pickSavedAddress(isFrom: false),
              ),
              if (_fromLocation != null && _toLocation != null) ...[
                const SizedBox(height: 14),
                _TripFeeBox(
                  loading: _feeLoading,
                  deliveryFee: _deliveryFee,
                  serviceFee: _serviceFee,
                  handlingFee: _selectedHandlingFee,
                  servicePrice: _parseOfferPrice(_priceCtrl.text),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                srTr('your_price', 'Price for this service'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                srTr(
                  'price_accept_faster',
                  'Choose 5, 10, or 15 DH so your request is accepted faster.',
                ),
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final amount in _pricePresets)
                    _PriceChoice(
                      label:
                          '$amount ${srTr('currency_short', 'DH')}',
                      selected: _selectedPreset == amount,
                      onTap: () => _selectPreset(amount),
                    ),
                  _PriceChoice(
                    label: srTr('price_custom', 'Custom'),
                    selected: _customPrice,
                    onTap: _selectCustomPrice,
                  ),
                ],
              ),
              if (_customPrice) ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textAlign: TextAlign.start,
                  textDirection: srTextDirection(context),
                  decoration: InputDecoration(
                    labelText: srTr('price_custom', 'Custom'),
                    hintText: srTr(
                      'your_price_hint',
                      'The price you will pay for this service',
                    ),
                    suffixText: srTr('currency_short', 'DH'),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
              ],
              const SizedBox(height: 16),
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
                      'e.g. Pick up my order from a store, buy groceries, or deliver a gift…',
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    alignLabelWithHint: true,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().length < 10) {
                      return srTr(
                        'what_needed_min',
                        'Please write at least 10 characters',
                      );
                    }
                    return null;
                  },
                ),
              if (_handlingOptions.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  srTr('handling_labels', 'How should this be handled?'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = 8.0;
                    final width = (constraints.maxWidth - gap * 2) / 3;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final label in _handlingOptions)
                          SizedBox(
                            width: width,
                            child: Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => _toggleHandlingLabel(label.id),
                                child: Container(
                                  padding: const EdgeInsets.fromLTRB(4, 6, 6, 8),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: _selectedHandlingIds.contains(label.id)
                                          ? AppColors.primary
                                          : AppColors.hairlineSoft,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Checkbox(
                                            value: _selectedHandlingIds.contains(
                                              label.id,
                                            ),
                                            onChanged: (_) =>
                                                _toggleHandlingLabel(label.id),
                                            visualDensity: VisualDensity.compact,
                                            materialTapTargetSize:
                                                MaterialTapTargetSize.shrinkWrap,
                                            activeColor: AppColors.primary,
                                          ),
                                          Expanded(
                                            child: Text(
                                              label.localizedTitle(
                                                context.locale.languageCode,
                                              ),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.ink,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (label.fee > 0)
                                        Padding(
                                          padding: const EdgeInsetsDirectional.only(
                                            start: 8,
                                          ),
                                          child: Text(
                                            '+${srWholeAmount(label.fee)} ${srTr('currency_short', 'DH')}',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
              const SizedBox(height: 16),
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
                srTr(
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
                          srTr('send_to_drivers', 'Send to drivers'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _PriceChoice extends StatelessWidget {
  const _PriceChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.hairline,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: selected ? AppColors.onPrimary : AppColors.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _TripFeeBox extends StatelessWidget {
  const _TripFeeBox({
    required this.loading,
    required this.deliveryFee,
    required this.serviceFee,
    required this.handlingFee,
    required this.servicePrice,
  });

  final bool loading;
  final double? deliveryFee;
  final double? serviceFee;
  final double handlingFee;
  final double? servicePrice;

  @override
  Widget build(BuildContext context) {
    final delivery = deliveryFee ?? 0;
    final service = serviceFee ?? 0;
    final handling = handlingFee;
    final offer = servicePrice ?? 0;
    final shownDelivery = delivery + service;
    final total = offer + delivery + service + handling;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.hairlineSoft),
      ),
      child: loading || deliveryFee == null
          ? Text(
              srTr('delivery_fee_calculating', 'Calculating delivery…'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  srTr('row_delivery_fee', 'Delivery fee'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${srWholeAmount(shownDelivery)} ${srTr('currency_short', 'DH')}',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                if (handling > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    srTr('handling_fee', 'Handling fee'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${srWholeAmount(handling)} ${srTr('currency_short', 'DH')}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ],
                if (offer >= 1 || handling > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${srTr('you_pay', 'You pay')} ${srWholeAmount(total)} ${srTr('currency_short', 'DH')}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _LocationPickerCard extends StatelessWidget {
  const _LocationPickerCard({
    required this.title,
    required this.emptyHint,
    required this.location,
    required this.saved,
    required this.error,
    required this.savedCount,
    required this.onPickMap,
    required this.onPickSaved,
    this.giftHint,
  });

  final String title;
  final String emptyHint;
  final String? giftHint;
  final LocationModel? location;
  final SavedAddressModel? saved;
  final String? error;
  final int savedCount;
  final VoidCallback onPickMap;
  final VoidCallback onPickSaved;

  @override
  Widget build(BuildContext context) {
    final hasLocation = location != null;
    final addressLabel = !hasLocation
        ? srTr('no_location', 'No location selected')
        : (saved != null
            ? saved!.fullAddress
            : (location!.address.trim().isNotEmpty
                ? location!.address
                : location!.fullAddress));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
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
            color: hasLocation ? AppColors.surfaceStrong : Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: error != null
                  ? AppColors.primary
                  : (hasLocation
                      ? AppColors.surfaceStrong
                      : AppColors.hairlineSoft),
              width: error != null ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      hasLocation ? Icons.place : Icons.place_outlined,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hasLocation
                              ? (saved?.label ??
                                  srTr(
                                    'selected_location',
                                    'Selected location',
                                  ))
                              : emptyHint,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: hasLocation ? AppColors.ink : AppColors.body,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          addressLabel,
                          textAlign: TextAlign.start,
                          textDirection: srTextDirection(context),
                          style: TextStyle(
                            fontSize: 13,
                            color: hasLocation ? AppColors.body : AppColors.muted,
                          ),
                        ),
                        if (giftHint != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            giftHint!,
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
                      onPressed: onPickMap,
                      icon: const Icon(Icons.edit_location_alt, size: 16),
                      label: Text(
                        hasLocation
                            ? srTr('change', 'Change')
                            : srTr('new_on_map', 'New on map'),
                        style: const TextStyle(fontSize: 13),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        backgroundColor:
                            hasLocation ? Colors.white : Colors.transparent,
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
                      onPressed: savedCount == 0 ? null : onPickSaved,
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
                        backgroundColor:
                            hasLocation ? Colors.white : Colors.transparent,
                        disabledForegroundColor:
                            AppColors.muted.withValues(alpha: 0.5),
                        side: BorderSide(
                          color: savedCount == 0
                              ? AppColors.muted.withValues(alpha: 0.3)
                              : AppColors.appBar.withValues(alpha: 0.6),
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
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(
            error!,
            style: const TextStyle(color: AppColors.primary, fontSize: 12),
          ),
        ],
      ],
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
  List<ServiceRequestQuote> _offers = const [];
  bool _active = true;
  bool _openingChat = false;
  bool _cancelledFromRtdb = false;
  bool _loadingOffers = false;
  int? _actingQuoteId;
  late final AnimationController _pulse;
  StreamSubscription<DatabaseEvent>? _rtdbSub;
  StreamSubscription<RemoteMessage>? _fcmSub;
  Timer? _apiFallbackTimer;

  String _moneyLabel(double value) => srWholeAmount(value);

  @override
  void initState() {
    super.initState();
    _request = widget.request;
    _offers = widget.request.pendingQuotes
        .where((q) => q.isPending)
        .toList(growable: false);
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refreshOffers());
      unawaited(_startRealtimeWait());
    });
  }

  void _startApiFallback() {
    if (_apiFallbackTimer != null || !_active) return;
    _apiFallbackTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (!_active || !mounted) {
        _stopApiFallback();
        return;
      }
      unawaited(_refreshOffers(openChatIfReady: true));
    });
  }

  void _stopApiFallback() {
    _apiFallbackTimer?.cancel();
    _apiFallbackTimer = null;
  }

  Future<void> _startRealtimeWait() async {
    if (!_active || !mounted) return;

    _fcmSub = FirebaseMessaging.onMessage.listen((msg) {
      final type = msg.data['type']?.toString();
      if (type == 'service_request_offer' ||
          type == 'service_request_quoted') {
        unawaited(_refreshOffers());
      } else if (type == 'service_request_claimed' ||
          type == 'service_request_accepted' ||
          type == 'service_request_quote_accepted') {
        unawaited(_refreshOffers(openChatIfReady: true));
      }
    });

    final authed = await _ensureFirebaseAuth();
    if (!_active || !mounted) return;
    if (!authed) {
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
          _stopApiFallback();
          final value = event.snapshot.value;
          if (value is! Map) return;
          _handleOpenEvent(Map<Object?, Object?>.from(value));
        },
        onError: (_) {
          _startApiFallback();
        },
      );
    } catch (_) {
      _startApiFallback();
    }
  }

  Future<bool> _ensureFirebaseAuth() async {
    try {
      return await FirebaseAuthService.ensureSignedInForAppUser();
    } catch (_) {
      final current = FirebaseAuth.instance.currentUser;
      return current != null && !current.isAnonymous;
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

    if (action == 'new_offer' || (status == 'open' && action.isNotEmpty)) {
      unawaited(_refreshOffers());
      return;
    }

    final ready = status == 'accepted' ||
        status == 'claimed' ||
        status == 'quoted' ||
        (action == 'remove_open' &&
            (status == 'accepted' || status == 'claimed'));
    if (ready) {
      unawaited(_refreshOffers(openChatIfReady: true));
    }
  }

  Future<void> _refreshOffers({bool openChatIfReady = false}) async {
    if (!_active || !mounted) return;
    if (_loadingOffers && !openChatIfReady) return;
    _loadingOffers = true;
    try {
      final repo = ref.read(serviceRequestRepositoryProvider);
      final listed = await repo.listQuotes(_request.id);
      ServiceRequestModel? next;
      List<ServiceRequestQuote> offers = _offers;

      if (listed['success'] == true) {
        if (listed['request'] is ServiceRequestModel) {
          next = listed['request'] as ServiceRequestModel;
        }
        if (listed['quotes'] is List<ServiceRequestQuote>) {
          offers = (listed['quotes'] as List<ServiceRequestQuote>)
              .where((q) => q.isPending)
              .toList(growable: false);
        } else if (next != null) {
          offers = next.pendingQuotes
              .where((q) => q.isPending)
              .toList(growable: false);
        }
      } else {
        final shown = await repo.show(_request.id);
        if (shown['success'] == true &&
            shown['request'] is ServiceRequestModel) {
          next = shown['request'] as ServiceRequestModel;
          offers = next.pendingQuotes
              .where((q) => q.isPending)
              .toList(growable: false);
        }
      }

      if (!mounted || !_active) return;
      if (next != null) {
        setState(() {
          _request = next!;
          _offers = offers;
        });
      } else {
        setState(() => _offers = offers);
      }

      final req = next ?? _request;
      if (req.isCancelled) {
        _active = false;
        _cancelledFromRtdb = true;
        _stopApiFallback();
        return;
      }

      final ready = req.isAccepted ||
          req.canChat ||
          (req.isClaimed && req.driver != null) ||
          (req.isQuoted && req.driver != null);
      if (openChatIfReady && ready) {
        await _openChat(req);
      }
    } catch (_) {
    } finally {
      _loadingOffers = false;
    }
  }

  Future<void> _openChat(ServiceRequestModel next) async {
    if (!_active || _openingChat) return;
    _openingChat = true;
    _active = false;
    _stopApiFallback();
    if (!mounted) return;
    AppRouter.replaceTop(
      context,
      ServiceRequestChatPage(
        requestId: next.id,
        isDriver: false,
        initialRequest: next,
      ),
    );
  }

  Future<void> _acceptOffer(ServiceRequestQuote quote) async {
    if (_actingQuoteId != null) return;
    setState(() => _actingQuoteId = quote.id);
    try {
      final result = await ref.read(serviceRequestRepositoryProvider).acceptQuote(
            _request.id,
            quoteId: quote.id,
          );
      if (!mounted) return;
      if (result['success'] == true &&
          result['request'] is ServiceRequestModel) {
        final next = result['request'] as ServiceRequestModel;
        setState(() {
          _request = next;
          _offers = const [];
        });
        await _openChat(next);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['error_key']?.toString() ??
                  srTr('offer_accept_failed', 'Could not accept offer'),
            ),
          ),
        );
        unawaited(_refreshOffers());
      }
    } finally {
      if (mounted) setState(() => _actingQuoteId = null);
    }
  }

  Future<void> _denyOffer(ServiceRequestQuote quote) async {
    if (_actingQuoteId != null) return;
    setState(() => _actingQuoteId = quote.id);
    try {
      final result = await ref.read(serviceRequestRepositoryProvider).denyQuote(
            _request.id,
            quoteId: quote.id,
          );
      if (!mounted) return;
      if (result['success'] == true) {
        if (result['request'] is ServiceRequestModel) {
          final next = result['request'] as ServiceRequestModel;
          setState(() {
            _request = next;
            _offers = next.pendingQuotes
                .where((q) => q.isPending)
                .toList(growable: false);
          });
        } else {
          setState(() {
            _offers = _offers.where((q) => q.id != quote.id).toList();
          });
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result['error_key']?.toString() ??
                  srTr('offer_deny_failed', 'Could not decline offer'),
            ),
          ),
        );
        unawaited(_refreshOffers());
      }
    } finally {
      if (mounted) setState(() => _actingQuoteId = null);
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
      unawaited(
        ref.read(clientServiceRequestsProvider.notifier).removeById(_request.id),
      );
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
    final fromAddress =
        (_request.pickupAddressApprox ?? _request.pickupAddressFull ?? '')
            .trim();
    final toAddress =
        (_request.addressApprox ?? _request.addressFull ?? '').trim();
    final tripLabel = [
      if (fromAddress.isNotEmpty) fromAddress,
      if (toAddress.isNotEmpty) toAddress,
    ].join(' → ');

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
              onPressed: () {
                // Keep Chats tab in sync when leaving waiting without a refresh.
                unawaited(
                  ref
                      .read(clientServiceRequestsProvider.notifier)
                      .upsert(_request),
                );
                // Draw attention to Chats after leaving the waiting screen.
                unawaited(
                  ref
                      .read(chatUnreadProvider.notifier)
                      .markServiceRequest(_request.id),
                );
                Navigator.pop(context);
              },
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              children: [
                if (_offers.isEmpty) ...[
                  const SizedBox(height: 8),
                  ScaleTransition(
                    scale: Tween<double>(begin: 0.94, end: 1.06).animate(
                      CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
                    ),
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        cancelled
                            ? Icons.cancel_outlined
                            : Icons.delivery_dining_rounded,
                        size: 32,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ] else
                  const SizedBox(height: 4),
                Text(
                  cancelled
                      ? srTr('request_cancelled', 'This request was cancelled')
                      : (_offers.isEmpty
                          ? srTr(
                              'waiting_offers',
                              'Waiting for drivers…',
                            )
                          : srTr(
                              'choose_offer',
                              'Choose a driver',
                            )),
                  style: TextStyle(
                    fontSize: _offers.isEmpty ? 20 : 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                    height: 1.25,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (!cancelled && _offers.isEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    _offers.isEmpty
                        ? srTr(
                            'waiting_offers_hint',
                            'Drivers can accept your price or send another. You choose one.',
                          )
                        : srTr(
                            'waiting_offers_pick_hint',
                            'Pick one driver. The others are declined.',
                          ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.body,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(
                    14,
                    _offers.isEmpty ? 12 : 8,
                    14,
                    _offers.isEmpty ? 12 : 8,
                  ),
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
                        maxLines: _offers.isEmpty ? 4 : 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.start,
                        textDirection: srTextDirection(context),
                        style: TextStyle(
                          fontSize: _offers.isEmpty ? 15 : 13,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      if (_request.handlingLabels.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        HandlingLabelChips(labels: _request.handlingLabels),
                      ],
                      if ((_request.clientOfferAmount ?? 0) > 0) ...[
                        const SizedBox(height: 10),
                        Text(
                          srTr(
                            'faster_accept_amount',
                            'Added for a faster accept',
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_moneyLabel(_request.clientOfferAmount!)} ${srTr('currency_short', 'DH')}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                        ),
                        if ((((_request.deliveryFee ?? 0) - _request.handlingFee)
                                    .clamp(0, double.infinity) +
                                (_request.serviceFee ?? 0)) >
                            0) ...[
                          const SizedBox(height: 8),
                          Text(
                            srTr('row_delivery_fee', 'Delivery fee'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_moneyLabel(((_request.deliveryFee ?? 0) - _request.handlingFee).clamp(0, double.infinity) + (_request.serviceFee ?? 0))} ${srTr('currency_short', 'DH')}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                        if (_request.handlingFee > 0) ...[
                          const SizedBox(height: 8),
                          Text(
                            srTr('handling_fee', 'Handling fee'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_moneyLabel(_request.handlingFee)} ${srTr('currency_short', 'DH')}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.ink,
                            ),
                          ),
                        ],
                        if (_request.clientPayTotal != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            '${srTr('you_pay', 'You pay')} ${_moneyLabel(_request.clientPayTotal!)} ${srTr('currency_short', 'DH')}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                      if (tripLabel.isNotEmpty) ...[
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
                                tripLabel,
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
                if (!cancelled) ...[
                  const SizedBox(height: 16),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      srTr('offers_title', 'Offers'),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _offers.isEmpty
                        ? Center(
                            child: Text(
                              srTr(
                                'no_offers_yet',
                                'No offers yet — hang tight',
                              ),
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _offers.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final offer = _offers[index];
                              final clientPrice =
                                  _request.clientOfferAmount ?? 0;
                              return _DriverPriceCard(
                                offer: offer,
                                acceptedYourPrice: clientPrice > 0 &&
                                    (offer.itemsAmount - clientPrice).abs() <
                                        0.01,
                                busy: _actingQuoteId == offer.id,
                                locked: _actingQuoteId != null,
                                onDecline: () => _denyOffer(offer),
                                onAccept: () => _acceptOffer(offer),
                              );
                            },
                          ),
                  ),
                ] else ...[
                  const Spacer(),
                  Text(
                    srTr('request_cancelled', 'This request was cancelled'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _srMoney(double value) {
  return '${srWholeAmount(value)} ${srTr('currency_short', 'DH')}';
}

class _DriverPriceCard extends StatelessWidget {
  const _DriverPriceCard({
    required this.offer,
    required this.acceptedYourPrice,
    required this.busy,
    required this.locked,
    required this.onDecline,
    required this.onAccept,
  });

  final ServiceRequestQuote offer;
  final bool acceptedYourPrice;
  final bool busy;
  final bool locked;
  final VoidCallback onDecline;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final name = offer.driver?.name?.trim().isNotEmpty == true
        ? offer.driver!.name!.trim()
        : srTr('driver', 'Driver');
    final rating = offer.driver?.avgRating;
    final deliveries = offer.driver?.deliveriesCount ?? 0;
    final note = offer.message?.trim() ?? '';

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.hairlineSoft),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PeerAvatar(
                name: name,
                avatarUrl: offer.driver?.avatar,
                radius: 22,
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
                        fontSize: 16,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (rating != null) '★ ${rating.toStringAsFixed(1)}',
                        srTr(
                          'driver_deliveries_count',
                          '{count} deliveries',
                          namedArgs: {'count': '$deliveries'},
                        ),
                      ].join('  ·  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            acceptedYourPrice
                ? srTr(
                    'accepted_faster_amount_line',
                    'This driver accepted the amount you added',
                  )
                : offer.itemsAmount > 0
                    ? srTr(
                        'offered_price_line',
                        'This driver offered this price',
                      )
                    : srTr(
                        'accepted_request_line',
                        'This driver accepted the request',
                      ),
            style: const TextStyle(
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: AppColors.navy,
            ),
          ),
          const SizedBox(height: 12),
          if (acceptedYourPrice || offer.itemsAmount > 0)
            _priceRow(
              acceptedYourPrice
                  ? srTr('faster_accept_amount', 'Added for a faster accept')
                  : srTr('driver_price_line', "Driver's price"),
              _srMoney(offer.itemsAmount),
            ),
          _priceRow(
            srTr('row_delivery_fee', 'Delivery fee'),
            _srMoney(offer.deliveryFee + offer.serviceFee),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.cream,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    srTr('you_pay', 'You pay'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                Text(
                  _srMoney(offer.total),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            srTr(
              'request_done_total_note',
              'This total is only to get the request done. Anything the driver buys for you is not included.',
            ),
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.35,
              color: AppColors.muted,
            ),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              note,
              style: const TextStyle(
                fontSize: 13,
                height: 1.35,
                color: AppColors.body,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.hairline),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: busy || locked ? null : onDecline,
                  child: Text(srTr('decline', 'Decline')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                    backgroundColor: AppColors.primary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: busy || locked ? null : onAccept,
                  child: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          srTr('accept_this_driver', 'Accept this driver'),
                          textAlign: TextAlign.center,
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _priceRow(String label, String amount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.body,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            amount,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
