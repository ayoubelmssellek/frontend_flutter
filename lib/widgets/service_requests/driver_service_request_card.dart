import 'package:flutter/material.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/theme/app_colors.dart';

/// Driver-facing service request card — aligned with client active-card logic
/// (status → headline / accent / CTA) and current request lifecycle.
class DriverServiceRequestCard extends StatelessWidget {
  const DriverServiceRequestCard({
    super.key,
    required this.request,
    required this.onTap,
    this.onPrimaryAction,
    this.onChangePrice,
    this.myOfferAmount,
    this.busy = false,
    this.compact = false,
  });

  final ServiceRequestModel request;
  final VoidCallback onTap;

  /// Accept the client's price (open) or Chat (claimed+). If null, only [onTap] is used.
  final VoidCallback? onPrimaryAction;

  /// Driver sends a different price. Shown next to accept on open requests.
  final VoidCallback? onChangePrice;

  /// This driver's current pending fare, when they already offered.
  final double? myOfferAmount;
  final bool busy;

  /// Tighter layout for message inbox rows.
  final bool compact;

  Color get _accent {
    switch (request.normalizedStatus) {
      case 'open':
        return AppColors.primary;
      case 'claimed':
      case 'quoted':
        return const Color(0xFF0B7A6F);
      case 'accepted':
        return const Color(0xFFC97800);
      case 'delivered':
        return Colors.green.shade700;
      case 'completed':
        return AppColors.success;
      case 'cancelled':
        return AppColors.muted;
      default:
        return AppColors.primary;
    }
  }

  IconData get _icon {
    if (request.hasShoppingItems) return Icons.shopping_bag_outlined;
    switch (request.normalizedStatus) {
      case 'open':
        return Icons.handshake_outlined;
      case 'claimed':
      case 'quoted':
        return Icons.request_quote_outlined;
      case 'accepted':
        return Icons.delivery_dining_rounded;
      case 'delivered':
        return Icons.task_alt_outlined;
      case 'completed':
        return Icons.check_circle_rounded;
      case 'cancelled':
        return Icons.cancel_outlined;
      default:
        return Icons.handshake_outlined;
    }
  }

  /// Driver-perspective headline (not raw status dump).
  String get _headline {
    switch (request.normalizedStatus) {
      case 'open':
        return request.hasShoppingItems
            ? srTr('driver_card_new_shopping', 'New shopping request')
            : srTr('driver_card_new_request', 'New request');
      case 'claimed':
        return srTr('driver_card_send_price', 'Send a price offer');
      case 'quoted':
        return srTr('driver_card_awaiting_client', 'Waiting for client');
      case 'accepted':
        return srTr('driver_card_in_progress', 'In progress');
      case 'delivered':
        return srTr('driver_card_awaiting_confirm', 'Awaiting client confirm');
      case 'completed':
        return srTr('status_completed', 'Completed');
      case 'cancelled':
        return srTr('status_cancelled', 'Cancelled');
      default:
        return srStatusLabelShort(request.status);
    }
  }

  String get _idLabel {
    final id = request.publicId.isNotEmpty
        ? request.publicId
        : '#${request.id}';
    return '${srTr('request_label', 'Request')} $id';
  }

  String _money(double value) {
    return value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2);
  }

  String get _ctaLabel {
    if (request.isOpen) {
      final price = request.clientOfferAmount;
      if (price != null && price > 0) {
        return srTr(
          'accept_client_price',
          'Accept {amount} DH',
          namedArgs: {'amount': _money(price)},
        );
      }
      return srTr('accept', 'Accept');
    }
    if (request.canChat ||
        request.isClaimed ||
        request.isQuoted ||
        request.isAccepted) {
      return srTr('active_card_open_chat', 'Chat');
    }
    return srTr('view', 'View');
  }

  /// 0 find · 1 price · 2 do — same flow as client active card.
  int get _step {
    switch (request.normalizedStatus) {
      case 'open':
        return 0;
      case 'claimed':
      case 'quoted':
        return 1;
      case 'accepted':
      case 'delivered':
        return 2;
      case 'completed':
        return 3;
      default:
        return 0;
    }
  }

  String get _preview {
    if (request.hasShoppingItems) {
      return srTr(
        'shopping_preview',
        '{count} items to buy — tap for list',
        namedArgs: {'count': '${request.items.length}'},
      );
    }
    return request.description.trim();
  }

  String? get _quoteHint {
    final q = request.acceptedQuote ?? request.activeQuote;
    if (q == null || q.total <= 0) return null;
    final amount = q.total.toStringAsFixed(
      q.total.truncateToDouble() == q.total ? 0 : 2,
    );
    return srTr(
      'driver_card_quote_total',
      '{amount} DH',
      namedArgs: {'amount': amount},
    );
  }

  String? get _distanceHint {
    final km = request.distanceKm;
    if (km == null || km <= 0) return null;
    final value = km < 10 ? km.toStringAsFixed(1) : km.toStringAsFixed(0);
    return srTr(
      'driver_card_distance',
      '{km} km',
      namedArgs: {'km': value},
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent;
    final showStepper = !request.isOpen &&
        !request.isCancelled &&
        !request.isCompleted &&
        !compact;
    final quote = _quoteHint;
    final distance = _distanceHint;
    final clientName = request.client?.name?.trim();
    final address = (request.addressApprox ?? request.addressFull)?.trim();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.canvas,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.18)),
            boxShadow: [
              BoxShadow(
                color: AppColors.ink.withValues(alpha: 0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, 14, 14, compact ? 12 : 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(_icon, size: 22, color: accent),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _headline,
                            style: TextStyle(
                              fontSize: compact ? 15 : 16,
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                              color: accent,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _idLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!request.isOpen)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          srStatusLabelShort(request.status),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: accent,
                          ),
                        ),
                      ),
                  ],
                ),

                if (showStepper) ...[
                  const SizedBox(height: 12),
                  _DriverRequestStepper(
                    activeStep: _step.clamp(0, 2),
                    completed: _step >= 3,
                    accent: accent,
                  ),
                ],

                if (request.isOpen &&
                    request.clientOfferAmount != null &&
                    request.clientOfferAmount! > 0) ...[
                  const SizedBox(height: 10),
                  Text(
                    srTr(
                      'service_price_amount',
                      'Service {amount}',
                      namedArgs: {
                        'amount':
                            '${_money(request.clientOfferAmount!)} ${srTr('currency_short', 'DH')}',
                      },
                    ),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                  if ((request.deliveryFee ?? 0) > 0) ...[
                    const SizedBox(height: 2),
                    Text(
                      srTr(
                        'delivery_fee_added_amount',
                        'Delivery fee added: {amount}',
                        namedArgs: {
                          'amount':
                              '${_money(request.deliveryFee!)} ${srTr('currency_short', 'DH')}',
                        },
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.body,
                      ),
                    ),
                  ],
                  if (request.clientPayTotal != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      srTr(
                        'client_pays',
                        'Client pays {amount}',
                        namedArgs: {
                          'amount':
                              '${_money(request.clientPayTotal!)} ${srTr('currency_short', 'DH')}',
                        },
                      ),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ],
                if (request.isOpen &&
                    myOfferAmount != null &&
                    myOfferAmount! > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    srTr(
                      'you_offered',
                      'You offered {amount} DH',
                      namedArgs: {'amount': _money(myOfferAmount!)},
                    ),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ],

                if (_preview.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    _preview,
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ],

                if (!compact) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (request.hasShoppingItems)
                        _MetaChip(
                          label: srTr('shopping_badge', 'Shopping'),
                          bg: AppColors.appBar.withValues(alpha: 0.35),
                          fg: AppColors.ink,
                        ),
                      if (request.isGift)
                        _MetaChip(
                          label: srTr('gift_badge', 'Someone else'),
                          bg: const Color(0xFFFFF4EC),
                          fg: AppColors.primary,
                          border: const Color(0xFFFFD4B8),
                        ),
                      if (distance != null)
                        _MetaChip(
                          label: distance,
                          bg: AppColors.surfaceStrong,
                          fg: AppColors.body,
                        ),
                      if (quote != null)
                        _MetaChip(
                          label: quote,
                          bg: accent.withValues(alpha: 0.12),
                          fg: accent,
                        ),
                    ],
                  ),
                  if (request.isGift &&
                      (request.recipientName?.trim().isNotEmpty ?? false)) ...[
                    const SizedBox(height: 8),
                    Text(
                      srTr(
                        'gift_to',
                        'To: {name}',
                        namedArgs: {
                          'name': request.recipientName!.trim(),
                        },
                      ),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                  if (!request.isOpen &&
                      clientName != null &&
                      clientName.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      clientName,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.green.shade700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (address != null &&
                      address.isNotEmpty &&
                      request.isOpen) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.place_outlined,
                          size: 14,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],

                const SizedBox(height: 12),
                if (request.isOpen && onChangePrice != null)
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 42,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              disabledBackgroundColor: AppColors.surfaceStrong,
                              disabledForegroundColor: AppColors.muted,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: busy
                                ? null
                                : (onPrimaryAction ?? onTap),
                            child: busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.onPrimary,
                                    ),
                                  )
                                : Text(
                                    _ctaLabel,
                                    maxLines: 2,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 42,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.ink,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              side: const BorderSide(color: AppColors.hairlineSoft),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: busy ? null : onChangePrice,
                            child: Text(
                              srTr('offer_another_price', 'Offer another price'),
                              maxLines: 2,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                else
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                      disabledBackgroundColor: AppColors.surfaceStrong,
                      disabledForegroundColor: AppColors.muted,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: busy
                        ? null
                        : (onPrimaryAction ?? onTap),
                    child: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.onPrimary,
                            ),
                          )
                        : Text(
                            _ctaLabel,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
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

class _MetaChip extends StatelessWidget {
  const _MetaChip({
    required this.label,
    required this.bg,
    required this.fg,
    this.border,
  });

  final String label;
  final Color bg;
  final Color fg;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: border != null ? Border.all(color: border!) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}

class _DriverRequestStepper extends StatelessWidget {
  const _DriverRequestStepper({
    required this.activeStep,
    required this.completed,
    required this.accent,
  });

  final int activeStep;
  final bool completed;
  final Color accent;

  String _label(int i) {
    switch (i) {
      case 0:
        return srTr('active_card_step_find', 'Find');
      case 1:
        return srTr('active_card_step_price', 'Price');
      case 2:
        return srTr('active_card_step_do', 'Doing');
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    const stepCount = 3;
    return Column(
      children: [
        SizedBox(
          height: 14,
          child: Row(
            children: [
              for (var i = 0; i < stepCount; i++) ...[
                if (i > 0)
                  Expanded(
                    child: Container(
                      height: 3,
                      decoration: BoxDecoration(
                        color: (completed || i <= activeStep)
                            ? accent
                            : AppColors.hairline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Container(
                  width: (!completed && i == activeStep) ? 12 : 9,
                  height: (!completed && i == activeStep) ? 12 : 9,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: (completed || i <= activeStep)
                        ? accent
                        : Colors.white,
                    border: Border.all(
                      color: (completed || i <= activeStep)
                          ? accent
                          : AppColors.hairline,
                      width: (!completed && i == activeStep) ? 2.5 : 1.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            for (var i = 0; i < stepCount; i++)
              Expanded(
                child: Text(
                  _label(i),
                  textAlign: i == 0
                      ? TextAlign.start
                      : (i == stepCount - 1
                          ? TextAlign.end
                          : TextAlign.center),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: (completed || i == activeStep)
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: (completed || i <= activeStep)
                        ? AppColors.ink
                        : AppColors.mutedSoft,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
