// lib/widgets/checkout/price_breakdown_card.dart
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';

const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class PriceBreakdownCard extends StatelessWidget {
  final double subtotal;
  final double deliveryFee;
  final double serviceFee;
  final bool showDeliveryOptions;
  final String? selectedDeliveryOption;
  final String? selectedDeliveryMan;
  final Function(String)? onDeliveryOptionChanged;
  final VoidCallback? onSelectDeliveryMan;

  const PriceBreakdownCard({
    super.key,
    required this.subtotal,
    required this.deliveryFee,
    required this.serviceFee,
    this.showDeliveryOptions = false,
    this.selectedDeliveryOption,
    this.selectedDeliveryMan,
    this.onDeliveryOptionChanged,
    this.onSelectDeliveryMan,
  });

  @override
  Widget build(BuildContext context) {
    final total = subtotal + deliveryFee + serviceFee;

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
          // Header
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

          // Price rows
          _buildPriceRow(
            label: _tr('price_breakdown.subtotal', 'المجموع الفرعي'),
            amount: subtotal,
            icon: Icons.shopping_basket_outlined,
          ),
          const SizedBox(height: 10),

          _buildPriceRow(
            label: _tr('price_breakdown.delivery', 'رسوم التوصيل'),
            amount: deliveryFee,
            icon: Icons.delivery_dining,
          ),
          const SizedBox(height: 10),

          _buildServiceFeeRow(context, serviceFee),

          const SizedBox(height: 16),
          Divider(height: 1, color: lightGrey, thickness: 1),
          const SizedBox(height: 16),

          // Total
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
                Row(
                  children: [
                    Icon(Icons.payment, color: secondaryRed, size: 22),
                    const SizedBox(width: 10),
                    Text(
                      _tr('price_breakdown.total', 'المجموع الكلي'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: black,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${total.toStringAsFixed(2)} ${'common.currency'.tr()}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: secondaryRed,
                  ),
                ),
              ],
            ),
          ),

          // Delivery options (if enabled)
          if (showDeliveryOptions) ...[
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
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: greyText),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: black,
            ),
          ),
        ),
        Text(
          '${amount.toStringAsFixed(2)} ${'common.currency'.tr()}',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: black,
          ),
        ),
      ],
    );
  }

  Widget _buildServiceFeeRow(BuildContext context, double amount) {
    return Row(
      children: [
        Icon(Icons.info_outline, size: 18, color: greyText),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            children: [
              Text(
                _tr('price_breakdown.service_fee', 'رسوم الخدمة'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: black,
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => _showServiceFeeInfo(context),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: primaryYellow.withOpacity(0.15),
                  ),
                  child: Icon(
                    Icons.help_outline,
                    color: primaryYellow,
                    size: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
        Text(
          '${amount.toStringAsFixed(2)} ${'common.currency'.tr()}',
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

        if (selectedDeliveryOption == 'choose') ...[
          const SizedBox(height: 12),
          if (selectedDeliveryMan != null)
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
                      '${_tr("price_breakdown.selected", "محدد")}: $selectedDeliveryMan',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onSelectDeliveryMan,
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
              onPressed: onSelectDeliveryMan,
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
    final isSelected = selectedDeliveryOption == value;

    return GestureDetector(
      onTap: () => onDeliveryOptionChanged?.call(value),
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

  void _showServiceFeeInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: primaryYellow.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.info_outline, color: primaryYellow, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _tr('service_fee.title', 'رسوم الخدمة'),
                style: const TextStyle(
                  fontSize: 18,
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
            Text(
              _tr('service_fee.description', 'تغطي رسوم الخدمة:'),
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            const SizedBox(height: 12),
            _buildFeeItem(_tr('service_fee.maintenance', '• صيانة المنصة')),
            _buildFeeItem(_tr('service_fee.support', '• دعم العملاء')),
            _buildFeeItem(_tr('service_fee.development', '• تطوير التطبيق')),
            _buildFeeItem(_tr('service_fee.management', '• إدارة الطلبات')),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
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

  Widget _buildFeeItem(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text, style: const TextStyle(fontSize: 13, color: black)),
    );
  }
}
