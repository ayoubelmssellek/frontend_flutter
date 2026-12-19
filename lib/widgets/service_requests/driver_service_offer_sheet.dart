import 'package:flutter/material.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_dialogs.dart';
import 'package:food_app/widgets/service_requests/service_request_shopping_details.dart';

class DriverOfferSheetResult {
  const DriverOfferSheetResult({
    required this.servicePrice,
    this.note,
  });

  /// Full service price sent to the quote API (client offer + what the driver adds).
  final double servicePrice;
  final String? note;
}

Future<DriverOfferSheetResult?> showDriverCounterOfferSheet({
  required BuildContext context,
  required ServiceRequestModel request,
  bool includeNote = false,
}) {
  return AppBottomSheet.show<DriverOfferSheetResult>(
    context: context,
    title: srTr('offer_another_title', 'Your price'),
    child: _DriverCounterOfferBody(
      request: request,
      includeNote: includeNote,
    ),
  );
}

Future<bool> showDriverAcceptConfirmSheet({
  required BuildContext context,
  required ServiceRequestModel request,
}) async {
  final confirmed = await AppBottomSheet.show<bool>(
    context: context,
    title: (request.clientOfferAmount != null && request.clientOfferAmount! > 0)
        ? srTr('confirm_accept_price_title', 'Accept this price')
        : srTr('confirm_accept_request_title', 'Accept this request'),
    child: _DriverAcceptConfirmBody(request: request),
  );
  return confirmed == true;
}

double _clientOffer(ServiceRequestModel request) {
  final quote = request.activeQuote;
  if (quote != null && quote.isProposedByClient && quote.itemsAmount > 0) {
    return quote.itemsAmount.roundToDouble();
  }
  final price = request.clientOfferAmount;
  if (price == null || price <= 0) return 0;
  return price.roundToDouble();
}

double _fees(ServiceRequestModel request) =>
    request.addedTripFees.roundToDouble();

double? _parseAdded(String raw) {
  final cleaned = raw.trim().replaceAll(',', '.');
  if (cleaned.isEmpty) return null;
  final parsed = double.tryParse(cleaned);
  if (parsed == null) return null;
  final whole = parsed.roundToDouble();
  if (whole < 1) return null;
  return whole;
}

class _DriverCounterOfferBody extends StatefulWidget {
  const _DriverCounterOfferBody({
    required this.request,
    required this.includeNote,
  });

  final ServiceRequestModel request;
  final bool includeNote;

  @override
  State<_DriverCounterOfferBody> createState() => _DriverCounterOfferBodyState();
}

class _DriverCounterOfferBodyState extends State<_DriverCounterOfferBody> {
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _amountCtrl.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final added = _parseAdded(_amountCtrl.text);
    if (added == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(srTr('enter_valid_amount', 'Enter a valid amount')),
        ),
      );
      return;
    }
    final client = _clientOffer(widget.request);
    final servicePrice = client > 0 ? client + added : added;
    final note = _noteCtrl.text.trim();
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.pop(
        context,
        DriverOfferSheetResult(
          servicePrice: servicePrice,
          note: note.isEmpty ? null : note,
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final client = _clientOffer(widget.request);
    final fees = _fees(widget.request);
    final added = _parseAdded(_amountCtrl.text) ?? 0;
    final total = fees + client + added;
    final currency = srTr('currency_short', 'DH');

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.request.hasShoppingItems ||
            widget.request.photos.isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F7F7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: ServiceRequestShoppingDetails(
              request: widget.request,
              compact: true,
              showDescription: false,
            ),
          ),
          const SizedBox(height: 12),
        ],
        _DriverFareBreakdown(
          fees: fees,
          clientOffer: client,
          added: added,
          total: total,
          currency: currency,
        ),
        const SizedBox(height: 14),
        Text(
          srTr(
            'driver_offer_add_hint',
            'The amount you add is added on the total.',
          ),
          style: const TextStyle(
            fontSize: 13,
            height: 1.35,
            fontWeight: FontWeight.w600,
            color: AppColors.muted,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _amountCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: srTr('driver_offer_add', 'Amount you add'),
            suffixText: currency,
            filled: true,
            fillColor: Colors.white,
          ),
        ),
        if (widget.includeNote) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: srTr('note_optional', 'Note (optional)'),
              filled: true,
              fillColor: Colors.white,
            ),
          ),
        ],
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              elevation: 0,
            ),
            onPressed: _submit,
            child: Text(srTr('offer_another_price', 'Offer another price')),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: TextButton(
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                Navigator.pop(context);
              });
            },
            child: Text(srTr('cancel', 'Cancel')),
          ),
        ),
      ],
    );
  }
}

class _DriverAcceptConfirmBody extends StatelessWidget {
  const _DriverAcceptConfirmBody({required this.request});

  final ServiceRequestModel request;

  @override
  Widget build(BuildContext context) {
    final client = _clientOffer(request);
    final fees = _fees(request);
    final total = fees + client;
    final currency = srTr('currency_short', 'DH');
    final hasPrice = client > 0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          hasPrice
              ? srTr(
                  'confirm_accept_price_message',
                  'Accept {amount} DH? The client will see your offer and choose a driver.',
                  namedArgs: {'amount': srWholeAmount(client)},
                )
              : srTr(
                  'confirm_accept_request_message',
                  'Accept this request? The client will see your offer and choose a driver.',
                ),
          style: const TextStyle(
            fontSize: 14,
            height: 1.4,
            color: AppColors.body,
          ),
        ),
        const SizedBox(height: 14),
        _DriverFareBreakdown(
          fees: fees,
          clientOffer: client,
          added: 0,
          total: total,
          currency: currency,
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(srTr('accept', 'Accept')),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 48,
          child: TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(srTr('cancel', 'Cancel')),
          ),
        ),
      ],
    );
  }
}

class _DriverFareBreakdown extends StatelessWidget {
  const _DriverFareBreakdown({
    required this.fees,
    required this.clientOffer,
    required this.added,
    required this.total,
    required this.currency,
  });

  final double fees;
  final double clientOffer;
  final double added;
  final double total;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F7F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD7E3D2)),
      ),
      child: Column(
        children: [
          if (fees > 0)
            _FareRow(
              label: srTr('driver_fees_price', 'Fees'),
              value: '${srWholeAmount(fees)} $currency',
            ),
          if (clientOffer > 0)
            _FareRow(
              label: srTr('driver_client_offer', 'Client price'),
              value: '${srWholeAmount(clientOffer)} $currency',
            ),
          if (added > 0)
            _FareRow(
              label: srTr('driver_offer_add', 'Amount you add'),
              value: '${srWholeAmount(added)} $currency',
            ),
          if (fees > 0 || clientOffer > 0 || added > 0)
            const Divider(height: 16),
          _FareRow(
            label: srTr('driver_offer_total', 'Total'),
            valueWidget: _AnimatedTotal(
              value: total,
              currency: currency,
            ),
            bold: true,
          ),
        ],
      ),
    );
  }
}

class _FareRow extends StatelessWidget {
  const _FareRow({
    required this.label,
    this.value,
    this.valueWidget,
    this.bold = false,
  });

  final String label;
  final String? value;
  final Widget? valueWidget;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: bold ? 16 : 13,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
      color: bold ? AppColors.primary : AppColors.ink,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: style.copyWith(
                color: bold ? AppColors.ink : AppColors.body,
              ),
            ),
          ),
          valueWidget ?? Text(value ?? '', style: style),
        ],
      ),
    );
  }
}

class _AnimatedTotal extends StatelessWidget {
  const _AnimatedTotal({
    required this.value,
    required this.currency,
  });

  final double value;
  final String currency;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) {
        return Text(
          '${srWholeAmount(animated)} $currency',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.primary,
          ),
        );
      },
    );
  }
}
