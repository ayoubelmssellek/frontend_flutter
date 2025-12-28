// widgets/checkout/order_summary_widget.dart
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

class OrderSummaryWidget extends StatelessWidget {
  final double subtotal;
  final double deliveryFee;
  final double serviceFee;
  final String selectedDeliveryOption;
  final String? selectedDeliveryMan;
  final Function(String) onDeliveryOptionChanged;
  final VoidCallback onSelectDeliveryMan;

  const OrderSummaryWidget({
    super.key,
    required this.subtotal,
    required this.deliveryFee,
    required this.serviceFee,
    required this.selectedDeliveryOption,
    required this.selectedDeliveryMan,
    required this.onDeliveryOptionChanged,
    required this.onSelectDeliveryMan,
  });

  String _tr(String key, String fallback) {
    try {
      final translation = key.tr();
      return translation == key ? fallback : translation;
    } catch (e) {
      return fallback;
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = subtotal + deliveryFee + serviceFee;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF), // white
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF000000).withOpacity(0.05), // black with opacity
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
              Icon(Icons.receipt_long, color: const Color(0xFFC63232), size: 18), // secondaryRed
              const SizedBox(width: 6),
              Text(
                _tr("order_summary.title", "Order Summary"),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 16),
          _buildSummaryRow(_tr("order_summary.subtotal", "Subtotal"), subtotal),
          _buildSummaryRow(_tr("order_summary.delivery_fee", "Delivery Fee"), deliveryFee),
          _buildServiceFeeRow(serviceFee, context),
          const Divider(height: 20),
          _buildSummaryRow(_tr("order_summary.total", "Total"), total, isTotal: true),
          const SizedBox(height: 16),
          
          // Delivery Options
          Text(
            _tr("order_summary.delivery_preference", "Delivery Preference"),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildDeliveryOption(
                  _tr("order_summary.all_partners", "All Partners"),
                  _tr("order_summary.fastest_delivery", "Fastest delivery"),
                  'all',
                  Icons.group,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildDeliveryOption(
                  _tr("order_summary.choose_partner", "Choose Partner"),
                  _tr("order_summary.select_preferred", "Select preferred"),
                  'choose',
                  Icons.person,
                ),
              ),
            ],
          ),
          
          if (selectedDeliveryOption == 'choose') ...[
            const SizedBox(height: 12),
            if (selectedDeliveryMan != null)
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFCFC000).withOpacity(0.1), // primaryYellow with opacity
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Color(0xFFCFC000), size: 18), // primaryYellow
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${_tr("order_summary.selected", "Selected")}: $selectedDeliveryMan',
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    TextButton(
                      onPressed: onSelectDeliveryMan,
                      child: Text(
                        _tr("order_summary.change", "Change"),
                        style: const TextStyle(
                          color: Color(0xFFC63232), // secondaryRed
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFCFC000).withOpacity(0.1), // primaryYellow with opacity
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFCFC000).withOpacity(0.3)), // primaryYellow with opacity
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info, color: Color(0xFFCFC000), size: 18), // primaryYellow
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _tr("order_summary.select_delivery_partner", "Please select a delivery partner"),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                      ),
                    ),
                    ElevatedButton(
                      onPressed: onSelectDeliveryMan,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC63232), // secondaryRed
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        _tr("order_summary.select", "Select"),
                        style: const TextStyle(
                          color: Color(0xFFFFFFFF), // white
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildServiceFeeRow(double amount, BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                _tr("order_summary.service_fee", "Service Fee"),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF666666), // greyText
                ),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () => _showServiceFeeInfo(context),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFFC63232).withOpacity(0.1), // secondaryRed with opacity
                  ),
                  child: const Icon(
                    Icons.info_outline,
                    color: Color(0xFFC63232), // secondaryRed
                    size: 14,
                  ),
                ),
              ),
            ],
          ),
          Text(
            '${amount.toStringAsFixed(2)} ${_tr("order_summary.currency", "MAD")}',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Color(0xFF666666), // greyText
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(String label, double amount, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: isTotal ? 14 : 12,
              fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
              color: isTotal ? const Color(0xFF000000) : const Color(0xFF666666), // black : greyText
            ),
          ),
          Text(
            '${amount.toStringAsFixed(2)} ${_tr("order_summary.currency", "MAD")}',
            style: TextStyle(
              fontSize: isTotal ? 16 : 12,
              fontWeight: FontWeight.w700,
              color: isTotal ? const Color(0xFFC63232) : const Color(0xFF666666), // secondaryRed : greyText
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeliveryOption(String title, String subtitle, String value, IconData icon) {
    final isSelected = selectedDeliveryOption == value;
    
    return GestureDetector(
      onTap: () => onDeliveryOptionChanged(value),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected 
              ? const Color(0xFFC63232).withOpacity(0.1) // secondaryRed with opacity
              : const Color(0xFFF8F8F8), // greyBg
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected 
                ? const Color(0xFFC63232) // secondaryRed
                : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              icon, 
              color: isSelected ? const Color(0xFFC63232) : const Color(0xFF666666), // secondaryRed : greyText
              size: 18
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: isSelected ? const Color(0xFFC63232) : const Color(0xFF000000), // secondaryRed : black
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                color: const Color(0xFF666666), // greyText
                fontSize: 10,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  void _showServiceFeeInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        backgroundColor: Colors.white,
        title: Row(
          children: [
            const Icon(Icons.info_outline, color: Color(0xFFC63232)),
            const SizedBox(width: 8),
            Text(
              _tr("order_summary.service_fee_info_title", "Service Fee"),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            Text(
              _tr("order_summary.service_fee_covers", "This service fee covers:"),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 12),
            _buildInfoItem(_tr("order_summary.fee_item1", "• Platform maintenance and updates")),
            _buildInfoItem(_tr("order_summary.fee_item2", "• Customer support services")),
            _buildInfoItem(_tr("order_summary.fee_item4", "• App development and improvements")),
            _buildInfoItem(_tr("order_summary.fee_item5", "• Order management system")),
            const SizedBox(height: 16),
            Text(
              _tr("order_summary.fee_description", "This fee helps us provide you with a reliable and secure ordering experience."),
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF666666),
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              _tr("order_summary.got_it", "Got it"),
              style: const TextStyle(
                color: Color(0xFFC63232),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                color: Color(0xFF333333),
              ),
            ),
          ),
        ],
      ),
    );
  }
}