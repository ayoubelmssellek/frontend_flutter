import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/gift_delivery_info.dart';
import 'package:food_app/utils/phone_call.dart';

String _giftTr(String key, String fallback, {Map<String, String>? namedArgs}) {
  try {
    final full = 'gift_delivery.$key';
    final t = namedArgs == null ? full.tr() : full.tr(namedArgs: namedArgs);
    if (t == full || t.isEmpty) return fallback;
    return t;
  } catch (_) {
    return fallback;
  }
}

/// “From → To” card for deliver-to-someone-else (not always a gift).
class GiftDeliveryBanner extends StatelessWidget {
  const GiftDeliveryBanner({
    super.key,
    required this.info,
    this.compact = false,
  });

  final GiftDeliveryInfo info;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!info.isGift) return const SizedBox.shrink();

    final from = (info.senderName?.trim().isNotEmpty == true)
        ? info.senderName!.trim()
        : _giftTr('customer', 'Customer');
    final to = (info.recipientName?.trim().isNotEmpty == true)
        ? info.recipientName!.trim()
        : _giftTr('someone_else', 'Someone else');
    final phone = info.recipientPhone?.trim();
    final toAddr = info.recipientAddress?.trim();

    return Container(
      width: double.infinity,
      margin: compact ? EdgeInsets.zero : const EdgeInsets.only(bottom: 12),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 10 : 12,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4EC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFD4B8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.people_alt_outlined,
                  size: compact ? 16 : 18,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _giftTr('title', 'Someone else'),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: compact ? 13 : 14,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _partyRow(
            label: _giftTr('from', 'From'),
            value: from,
            icon: Icons.person_outline_rounded,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 11, top: 2, bottom: 2),
            child: Icon(
              Icons.arrow_downward_rounded,
              size: 14,
              color: AppColors.muted.withValues(alpha: 0.8),
            ),
          ),
          _partyRow(
            label: _giftTr('to', 'To'),
            value: to,
            address: toAddr,
            icon: Icons.place_outlined,
          ),
          if (phone != null && phone.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.phone_rounded, size: 16, color: AppColors.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_giftTr('recipient_phone_label', 'Recipient')}: $phone',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () => launchPhoneCall(phone),
                  icon: const Icon(Icons.call, size: 16),
                  label: Text(_giftTr('call', 'Call')),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _partyRow({
    required String label,
    required String value,
    required IconData icon,
    String? address,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RichText(
                text: TextSpan(
                  style: const TextStyle(fontSize: 13, color: AppColors.ink),
                  children: [
                    TextSpan(
                      text: '$label: ',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextSpan(
                      text: value,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              if (address != null && address.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  address,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.muted,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
