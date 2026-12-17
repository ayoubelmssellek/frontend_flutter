// lib/widgets/checkout/price_breakdown_card.dart
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/whole_dirham.dart';

String _tr(String key, String fallback, {Map<String, String>? namedArgs}) {
  try {
    final translation =
        namedArgs == null ? key.tr() : key.tr(namedArgs: namedArgs);
    return translation == key || translation.isEmpty ? fallback : translation;
  } catch (_) {
    return fallback;
  }
}

class PriceBreakdownCard extends StatefulWidget {
  final double subtotal;
  final double deliveryFee;
  final double serviceFee;
  final double collectFee;
  final double discountAmount;
  final double? totalOverride;
  final String? appliedPromoCode;
  final String? promoScopeNote;
  final bool promoValidated;
  final bool showDeliveryOptions;
  final String? selectedDeliveryOption;
  final String? selectedDeliveryMan;
  final Function(String)? onDeliveryOptionChanged;
  final VoidCallback? onSelectDeliveryMan;
  final bool feesLoading;
  /// e.g. "1.2 km" or "450 m"
  final String? deliveryDistanceLabel;
  final String? deliveryHintKey;
  final Map<String, String>? deliveryHintArgs;

  const PriceBreakdownCard({
    super.key,
    required this.subtotal,
    required this.deliveryFee,
    required this.serviceFee,
    this.collectFee = 0,
    this.discountAmount = 0.0,
    this.totalOverride,
    this.appliedPromoCode,
    this.promoScopeNote,
    this.promoValidated = false,
    this.showDeliveryOptions = false,
    this.selectedDeliveryOption,
    this.selectedDeliveryMan,
    this.onDeliveryOptionChanged,
    this.onSelectDeliveryMan,
    this.feesLoading = false,
    this.deliveryDistanceLabel,
    this.deliveryHintKey,
    this.deliveryHintArgs,
  });

  @override
  State<PriceBreakdownCard> createState() => _PriceBreakdownCardState();
}

class _PriceBreakdownCardState extends State<PriceBreakdownCard> {
  late double _previousTotal;
  late double _currentTotal;

  @override
  void initState() {
    super.initState();
    _currentTotal = _resolvedTotal;
    _previousTotal = _currentTotal;
  }

  @override
  void didUpdateWidget(covariant PriceBreakdownCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextTotal = _resolvedTotal;
    if ((_currentTotal - nextTotal).abs() > 0.0001) {
      _previousTotal = _currentTotal;
      _currentTotal = nextTotal;
    }
  }

  double get _resolvedTotal {
    final computed = wholeDirham(widget.subtotal) +
        wholeDirham(widget.deliveryFee) +
        wholeDirham(widget.serviceFee) +
        wholeDirham(widget.collectFee) -
        wholeDirham(widget.discountAmount);
    return (computed < 0 ? 0 : computed).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final total = _resolvedTotal;
    final totalLabel = _tr('price_breakdown.total', 'المجموع الكلي');
    final hasAppliedPromo = widget.appliedPromoCode != null &&
        widget.appliedPromoCode!.trim().isNotEmpty;
    final showCollect = wholeDirham(widget.collectFee) > 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: secondaryRed.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.receipt_long, color: secondaryRed, size: 20),
              ),
              const SizedBox(width: 10),
              Text(
                _tr('price_breakdown.title', 'ملخص الأسعار'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: black,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          _buildPriceRow(
            label: widget.discountAmount > 0
                ? _tr(
                    'price_breakdown.subtotal_before_discount',
                    'Subtotal before discounts',
                  )
                : _tr('price_breakdown.subtotal', 'المجموع الفرعي'),
            amount: widget.subtotal,
            icon: Icons.shopping_basket_outlined,
          ),
          const SizedBox(height: 10),

          if (widget.feesLoading)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                _tr(
                  widget.deliveryHintKey ?? 'price_breakdown.delivery_updating',
                  'جاري تحديث رسوم التوصيل…',
                ),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                ),
              ),
            ),

          _buildFeeRowWithInfo(
            context: context,
            label: _tr('price_breakdown.delivery_fee', 'رسوم التوصيل'),
            amount: widget.deliveryFee,
            icon: Icons.delivery_dining,
            trailingLoading: widget.feesLoading,
            onInfoTap: () => _showDeliveryFeeInfo(context),
          ),
          const SizedBox(height: 10),

          _buildFeeRowWithInfo(
            context: context,
            label: _tr('price_breakdown.service_fee', 'رسوم الخدمة'),
            amount: widget.serviceFee,
            icon: Icons.support_agent_outlined,
            trailingLoading: widget.feesLoading,
            onInfoTap: () => _showServiceFeeInfo(context),
          ),

          if (showCollect) ...[
            const SizedBox(height: 10),
            _buildFeeRowWithInfo(
              context: context,
              label: _tr('price_breakdown.collect_fee', 'رسوم الشراء'),
              amount: widget.collectFee,
              icon: Icons.shopping_bag_outlined,
              trailingLoading: widget.feesLoading,
              onInfoTap: () => _showCollectFeeInfo(context),
            ),
          ],

          AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            transitionBuilder: (child, animation) {
              final slide = Tween<Offset>(
                begin: const Offset(0, -0.15),
                end: Offset.zero,
              ).animate(
                CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
              );

              return FadeTransition(
                opacity: animation,
                child: SlideTransition(position: slide, child: child),
              );
            },
            child: widget.discountAmount > 0
                ? Column(
                    key: const ValueKey('discount-visible'),
                    children: [
                      const SizedBox(height: 10),
                      _buildPriceRow(
                        label: _tr('price_breakdown.discount', 'Discount'),
                        amount: -widget.discountAmount,
                        icon: Icons.discount_outlined,
                        valueColor: Colors.green.shade700,
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade50,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: Colors.green.shade200),
                          ),
                          child: Text(
                            '${_tr('price_breakdown.you_save', 'You save')}: ${widget.discountAmount.mad} ${'common.currency'.tr()}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.green.shade800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : const SizedBox(key: ValueKey('discount-hidden')),
          ),

          if (hasAppliedPromo) ...[
            const SizedBox(height: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.local_offer_outlined,
                      size: 18,
                      color: Colors.green.shade700,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${_tr('price_breakdown.promo_code', 'Promo code')}: ${widget.appliedPromoCode!.trim()}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.green.shade700,
                        ),
                      ),
                    ),
                  ],
                ),
                if ((widget.promoScopeNote ?? '').trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    widget.promoScopeNote!.trim(),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.green.shade800,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    widget.promoValidated
                        ? _tr('price_breakdown.promo_validated', 'Validated')
                        : _tr(
                            'price_breakdown.promo_pending',
                            'Pending validation',
                          ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: widget.promoValidated
                          ? Colors.green.shade700
                          : const Color(0xFFEF6C00),
                    ),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 16),
          Divider(height: 1, color: lightGrey, thickness: 1),
          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  secondaryRed.withOpacity(0.1),
                  secondaryRed.withOpacity(0.05),
                ],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.payment, color: secondaryRed, size: 22),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          totalLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: black,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (widget.feesLoading)
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                else
                  TweenAnimationBuilder<double>(
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    tween: Tween<double>(begin: _previousTotal, end: total),
                    builder: (context, animatedValue, child) {
                      return Text(
                        '${animatedValue.mad} ${'common.currency'.tr()}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: secondaryRed,
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),

          if (hasAppliedPromo && !widget.promoValidated)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _tr(
                  'price_breakdown.total_before_discount',
                  'Discount is calculated by the store after promo validation.',
                ),
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ),

          if (widget.showDeliveryOptions) ...[
            const SizedBox(height: 20),
            _buildDeliveryOptions(context),
          ],
        ],
      ),
    );
  }

  Widget _buildPriceRow({
    required String label,
    required double amount,
    required IconData icon,
    Color? valueColor,
    String? subtitle,
    bool trailingLoading = false,
  }) {
    return Row(
      crossAxisAlignment:
          subtitle != null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: greyText),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: black,
                ),
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.25,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailingLoading)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else
          Text(
            '${amount.mad} ${'common.currency'.tr()}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: valueColor ?? black,
            ),
          ),
      ],
    );
  }

  Widget _buildFeeRowWithInfo({
    required BuildContext context,
    required String label,
    required double amount,
    required IconData icon,
    required VoidCallback onInfoTap,
    String? subtitle,
    bool trailingLoading = false,
  }) {
    return Row(
      crossAxisAlignment:
          subtitle != null ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: greyText),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: black,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: onInfoTap,
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.25,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailingLoading)
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          )
        else
          Text(
            '${amount.mad} ${'common.currency'.tr()}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: black,
            ),
          ),
      ],
    );
  }

  Widget _buildDeliveryOptions(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _tr('price_breakdown.delivery_preference', 'تفضيل التوصيل'),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: black,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildDeliveryOption(
                title: _tr('price_breakdown.all_partners', 'جميع الشركاء'),
                subtitle: _tr('price_breakdown.fastest', 'الأسرع'),
                value: 'all',
                icon: Icons.group,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildDeliveryOption(
                title: _tr('price_breakdown.choose', 'اختيار'),
                subtitle: _tr('price_breakdown.preferred', 'المفضل'),
                value: 'choose',
                icon: Icons.person,
              ),
            ),
          ],
        ),
        if (widget.selectedDeliveryOption == 'choose') ...[
          const SizedBox(height: 12),
          if (widget.selectedDeliveryMan != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: primaryYellow.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: primaryYellow.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(Icons.check_circle, color: primaryYellow, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${_tr("price_breakdown.selected", "محدد")}: ${widget.selectedDeliveryMan}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: widget.onSelectDeliveryMan,
                    child: Text(
                      _tr('price_breakdown.change', 'تغيير'),
                      style: const TextStyle(
                        color: secondaryRed,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            ElevatedButton.icon(
              onPressed: widget.onSelectDeliveryMan,
              icon: const Icon(Icons.person_add, size: 18),
              label: Text(
                _tr('price_breakdown.select_driver', 'اختر موصل'),
                style: const TextStyle(fontSize: 13),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                foregroundColor: white,
                padding: const EdgeInsets.symmetric(
                  vertical: 12,
                  horizontal: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildDeliveryOption({
    required String title,
    required String subtitle,
    required String value,
    required IconData icon,
  }) {
    final isSelected = widget.selectedDeliveryOption == value;

    return GestureDetector(
      onTap: () => widget.onDeliveryOptionChanged?.call(value),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? secondaryRed.withOpacity(0.1) : lightGrey,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? secondaryRed : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: isSelected ? secondaryRed : greyText, size: 22),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: isSelected ? secondaryRed : black,
              ),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 10, color: greyText)),
          ],
        ),
      ),
    );
  }

  void _showFeeDialog({
    required BuildContext context,
    required String title,
    required List<String> bullets,
    String? lead,
  }) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: primaryYellow.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.info_outline, color: primaryYellow, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (lead != null && lead.isNotEmpty) ...[
              Text(
                lead,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 12),
            ],
            for (final b in bullets) _buildFeeItem(b),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              _tr('common.ok', 'حسناً'),
              style: const TextStyle(
                color: secondaryRed,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeliveryFeeInfo(BuildContext context) {
    final distance = widget.deliveryDistanceLabel?.trim();
    final distanceLine = (distance != null && distance.isNotEmpty)
        ? _tr(
            'delivery_fee.distance_line',
            'Distance used: {distance} (farthest store → you)',
            namedArgs: {'distance': distance},
          )
        : _tr(
            'delivery_fee.distance_pending',
            'Distance is calculated from the farthest store in your order to your delivery address.',
          );

    _showFeeDialog(
      context: context,
      title: _tr('delivery_fee.title', 'Delivery fee'),
      lead: _tr(
        'delivery_fee.description',
        'Why you pay delivery:',
      ),
      bullets: [
        distanceLine,
        _tr(
          'delivery_fee.how_calculated',
          '• Based on distance from the farthest store in your cart to your address',
        ),
        _tr(
          'delivery_fee.minimum',
          '• A minimum fee may apply for short distances',
        ),
        _tr(
          'delivery_fee.extra_shops',
          '• Extra shops in the same order can add a small fee',
        ),
      ],
    );
  }

  void _showServiceFeeInfo(BuildContext context) {
    _showFeeDialog(
      context: context,
      title: _tr('service_fee.title', 'رسوم الخدمة'),
      lead: _tr('service_fee.description', 'تغطي رسوم الخدمة:'),
      bullets: [
        _tr('service_fee.maintenance', '• صيانة المنصة'),
        _tr('service_fee.support', '• دعم العملاء'),
        _tr('service_fee.development', '• تطوير التطبيق'),
        _tr('service_fee.management', '• إدارة الطلبات'),
      ],
    );
  }

  void _showCollectFeeInfo(BuildContext context) {
    _showFeeDialog(
      context: context,
      title: _tr('collect_fee.title', 'Collect fee'),
      lead: _tr(
        'collect_fee.description',
        'Why you pay this fee:',
      ),
      bullets: [
        _tr(
          'collect_fee.why',
          '• For products without a fixed price (budget / weighable items)',
        ),
        _tr(
          'collect_fee.driver_work',
          '• Covers the extra time the driver spends shopping in the store',
        ),
        _tr(
          'collect_fee.how',
          '• Depends on how many budget items you ordered (with a max per shop)',
        ),
      ],
    );
  }

  Widget _buildFeeItem(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text, style: const TextStyle(fontSize: 13, color: black)),
    );
  }
}
