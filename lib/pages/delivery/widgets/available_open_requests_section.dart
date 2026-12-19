import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/delivery/delivery_driver_id_resolver.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/gift_delivery_info.dart';
import 'package:food_app/widgets/gift_delivery_banner.dart';
import 'package:food_app/pages/service_requests/service_request_trip_map_page.dart';
import 'package:food_app/widgets/service_requests/driver_service_request_card.dart';
import 'package:food_app/widgets/service_requests/service_request_shopping_details.dart';

/// Open service requests block shown on the Available (orders) tab.
class AvailableOpenRequestsSection extends ConsumerStatefulWidget {
  const AvailableOpenRequestsSection({super.key});

  @override
  ConsumerState<AvailableOpenRequestsSection> createState() =>
      _AvailableOpenRequestsSectionState();
}

class _AvailableOpenRequestsSectionState
    extends ConsumerState<AvailableOpenRequestsSection> {
  final Set<int> _claiming = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final loc = ref.read(selectedLocationProvider) ??
        ref.read(currentLocationProvider).valueOrNull;
    await ref.read(openServiceRequestsProvider.notifier).load(
          latitude: loc?.latitude,
          longitude: loc?.longitude,
        );
  }

  Future<void> _showGoneDialog({
    required String title,
    required String body,
  }) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(srTr('ok', 'OK')),
          ),
        ],
      ),
    );
  }

  String _money(double value) => srWholeAmount(value);

  int? _driverId() {
    final cached = ref.read(currentDeliveryManIdProvider);
    if (cached != null) return cached;
    final currentUser = ref.read(currentUserProvider).valueOrNull;
    final data = currentUser?['data'];
    if (data is Map) {
      return DeliveryDriverIdResolver.fromUserData(
        Map<String, dynamic>.from(data),
      );
    }
    return null;
  }

  double? _myOffer(ServiceRequestModel req) {
    final driverId = _driverId();
    if (driverId == null) return null;
    for (final quote in req.pendingQuotes) {
      if (quote.driverId == driverId && quote.total > 0) {
        return quote.itemsAmount > 0 ? quote.itemsAmount : quote.total;
      }
    }
    return null;
  }

  /// True when this driver already has a pending bid at the price Accept would send.
  bool _acceptAlreadySent(ServiceRequestModel req) {
    final driverId = _driverId();
    if (driverId == null) return false;
    final price = req.clientOfferAmount;
    final target = (price != null && price > 0) ? price : 0.0;
    for (final quote in req.pendingQuotes) {
      if (quote.driverId != driverId || !quote.isPending) continue;
      if ((quote.itemsAmount - target).abs() < 0.01) return true;
    }
    return false;
  }

  Future<bool> _confirmAcceptPrice(ServiceRequestModel req) async {
    final price = req.clientOfferAmount;
    final hasPrice = price != null && price > 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          hasPrice
              ? srTr('confirm_accept_price_title', 'Accept this price')
              : srTr('confirm_accept_request_title', 'Accept this request'),
        ),
        content: Text(
          hasPrice
              ? srTr(
                  'confirm_accept_price_message',
                  'Accept {amount} DH? The client will see your offer and choose a driver.',
                  namedArgs: {'amount': _money(price)},
                )
              : srTr(
                  'confirm_accept_request_message',
                  'Accept this request? The client will see your offer and choose a driver.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(srTr('cancel', 'Cancel')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(srTr('accept', 'Accept')),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<double?> _askCounterPrice(ServiceRequestModel req) async {
    final seed = req.clientOfferAmount;
    final initial = seed != null && seed > 0 ? _money(seed) : '';
    return showDialog<double>(
      context: context,
      builder: (ctx) => _CounterPriceDialog(
        initialText: initial,
        deliveryFee: req.addedTripFees,
      ),
    );
  }

  Future<void> _sendOffer(
    ServiceRequestModel req, {
    double? price,
    bool acceptClient = false,
  }) async {
    if (_claiming.contains(req.id)) return;
    setState(() => _claiming.add(req.id));
    try {
      final loc = ref.read(selectedLocationProvider) ??
          ref.read(currentLocationProvider).valueOrNull;
      final repo = ref.read(serviceRequestRepositoryProvider);
      final result = await repo.createQuote(
        req.id,
        offeredPrice: price,
        acceptClientPrice: acceptClient && price == null,
        driverLatitude: loc?.latitude,
        driverLongitude: loc?.longitude,
      );
      if (!mounted) return;
      if (result['success'] == true) {
        final raw = result['raw'];
        final alreadySent = raw is Map && raw['already_sent'] == true;
        if (!alreadySent) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                srTr(
                  'offer_sent',
                  'Offer sent. The client will choose a driver.',
                ),
              ),
            ),
          );
        }
        await _load();
        return;
      }

      final key = result['error_key']?.toString() ?? '';
      if (key == 'api.service_request_cancelled' ||
          key == 'api.service_request_expired' ||
          key == 'api.already_accepted') {
        ref.read(openServiceRequestsProvider.notifier).removeById(req.id);
      }
      if (key == 'api.service_request_cancelled') {
        await _showGoneDialog(
          title: srTr('request_cancelled_by_client_title', 'Request cancelled'),
          body: srTr(
            'request_cancelled_by_client_body',
            'This request was cancelled by the client.',
          ),
        );
      } else if (key == 'api.service_request_expired') {
        await _showGoneDialog(
          title: srTr('request_expired_title', 'Request expired'),
          body: srTr(
            'request_expired_body',
            'This request is no longer available.',
          ),
        );
      } else if (key == 'api.already_accepted') {
        await _showGoneDialog(
          title: srTr('request_taken_title', 'Already taken'),
          body: srTr(
            'request_taken_body',
            'The client already chose a driver.',
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              srTr('claim_failed', 'Could not send your price'),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _claiming.remove(req.id));
    }
  }

  Future<void> _acceptClientPrice(ServiceRequestModel req) async {
    final ok = await _confirmAcceptPrice(req);
    if (!ok || !mounted) return;
    await _sendOffer(req, acceptClient: true);
  }

  Future<void> _changePrice(ServiceRequestModel req) async {
    final price = await _askCounterPrice(req);
    if (price == null || !mounted) return;
    await _sendOffer(req, price: price);
  }

  void _showDetails(ServiceRequestModel req) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  req.publicId.isNotEmpty ? req.publicId : '#${req.id}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                if ((req.pickupAddressApprox ?? req.pickupAddressFull ?? '')
                    .trim()
                    .isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${srTr('from_location', 'From')}: ${(req.pickupAddressApprox ?? req.pickupAddressFull ?? '').trim()}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                if ((req.addressApprox ?? req.addressFull ?? '').trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${srTr('to_location', 'To')}: ${(req.addressApprox ?? req.addressFull ?? '').trim()}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                if (req.hasPickupLocation || req.hasDropoffLocation)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => openServiceRequestTripMap(ctx, req),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: Text(srTr('see_on_map', 'Map')),
                    ),
                  ),
                if (((req.clientOfferAmount ?? 0) +
                        (req.deliveryFee ?? 0) +
                        (req.serviceFee ?? 0)) >
                    0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      srTr(
                        'driver_you_take',
                        'You take {amount} DH',
                        namedArgs: {
                          'amount': _money(
                            (req.clientOfferAmount ?? 0) +
                                (req.deliveryFee ?? 0) +
                                (req.serviceFee ?? 0),
                          ),
                        },
                      ),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                if (((req.deliveryFee ?? 0) + (req.serviceFee ?? 0)) > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      srTr(
                        'delivery_fee_line',
                        'Delivery {amount} DH',
                        namedArgs: {
                          'amount': _money(
                            (req.deliveryFee ?? 0) + (req.serviceFee ?? 0),
                          ),
                        },
                      ),
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                Builder(
                  builder: (_) {
                    final gift = GiftDeliveryInfo.fromPayload(
                      isGift: req.isGift,
                      recipientName: req.recipientName,
                      recipientPhone: req.recipientPhone,
                      locationNotes: req.locationNotes,
                      senderName: req.client?.name,
                      recipientAddress:
                          req.addressFull ?? req.addressApprox,
                    );
                    if (!gift.isGift) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: GiftDeliveryBanner(
                        info: gift,
                        compact: true,
                      ),
                    );
                  },
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: ServiceRequestShoppingDetails(request: req),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    disabledBackgroundColor: AppColors.surfaceStrong,
                    disabledForegroundColor: AppColors.muted,
                    minimumSize: const Size.fromHeight(48),
                    elevation: 0,
                  ),
                  onPressed: _claiming.contains(req.id)
                      ? null
                      : () async {
                          Navigator.pop(ctx);
                          await _acceptClientPrice(req);
                        },
                  child: Text(
                    (req.clientOfferAmount != null && req.clientOfferAmount! > 0)
                        ? srTr(
                            'accept_client_price',
                            'Accept {amount} DH',
                            namedArgs: {'amount': _money(req.clientOfferAmount!)},
                          )
                        : srTr('accept', 'Accept'),
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: _claiming.contains(req.id)
                      ? null
                      : () async {
                          Navigator.pop(ctx);
                          await _changePrice(req);
                        },
                  child: Text(srTr('offer_another_price', 'Offer another price')),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(openServiceRequestsProvider);
    if (open.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          srTr('open_requests_section', 'Open requests'),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        for (final req in open.take(10)) ...[
          DriverServiceRequestCard(
            request: req,
            busy: _claiming.contains(req.id),
            myOfferAmount: _myOffer(req),
            acceptAlreadySent: _acceptAlreadySent(req),
            onTap: () => _showDetails(req),
            onPrimaryAction: () => _acceptClientPrice(req),
            onChangePrice: () => _changePrice(req),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 4),
        Text(
          srTr('store_orders_section', 'Store orders'),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// Owns the price field so it is disposed only after the dialog unmounts.
class _CounterPriceDialog extends StatefulWidget {
  const _CounterPriceDialog({
    required this.initialText,
    required this.deliveryFee,
  });

  final String initialText;
  final double deliveryFee;

  @override
  State<_CounterPriceDialog> createState() => _CounterPriceDialogState();
}

class _CounterPriceDialogState extends State<_CounterPriceDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.initialText,
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = double.tryParse(_ctrl.text.trim().replaceAll(',', '.'));
    if (parsed == null || parsed < 1) return;
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pop(context, parsed);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(srTr('offer_another_title', 'Your price')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            srTr(
              'offer_added_on_km',
              'This amount is added on the delivery fee. It is not the total.',
            ),
            style: const TextStyle(
              fontSize: 13,
              height: 1.35,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
          if (widget.deliveryFee > 0) ...[
            const SizedBox(height: 8),
            Text(
              srTr(
                'delivery_fee_line',
                'Delivery {amount} DH',
                namedArgs: {'amount': srWholeAmount(widget.deliveryFee)},
              ),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _ctrl,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: srTr('your_price', 'Your price'),
              suffixText: srTr('currency_short', 'DH'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              Navigator.pop(context);
            });
          },
          child: Text(srTr('cancel', 'Cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.onPrimary,
            elevation: 0,
          ),
          onPressed: _submit,
          child: Text(srTr('offer_another_price', 'Offer another price')),
        ),
      ],
    );
  }
}
