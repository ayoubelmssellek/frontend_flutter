import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_radii.dart';
import 'package:food_app/theme/app_shadows.dart';
import 'package:food_app/theme/app_spacing.dart';

String _offerTr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

class ShopCard extends StatelessWidget {
  final Shop shop;
  final VoidCallback onTap;

  const ShopCard({
    super.key,
    required this.shop,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasOffers = shop.hasActiveOffers;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.base),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: AppRadii.mdAll,
        boxShadow: AppShadows.float,
        border: hasOffers
            ? Border.all(color: AppColors.primary, width: 1)
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadii.mdAll,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildImageSection(),
              _buildBusinessInfo(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageSection() {
    final hasOffers = shop.hasActiveOffers;

    return Stack(
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(AppRadii.md),
            topRight: Radius.circular(AppRadii.md),
          ),
          child: SizedBox(
            height: 160,
            width: double.infinity,
            child: CustomNetworkImage(
              imageUrl: shop.coverImage ?? shop.avatarImage ?? '',
              width: double.infinity,
              height: 160,
              fit: BoxFit.cover,
            ),
          ),
        ),
        Positioned(
          top: AppSpacing.md,
          right: AppSpacing.md,
          child: _buildStatusBadge(shop.isOpen),
        ),
        if (hasOffers)
          Positioned(
            top: AppSpacing.md,
            left: AppSpacing.md,
            child: _buildOfferBadge(),
          ),
        if ((shop.avatarImage ?? '').isNotEmpty &&
            (shop.coverImage ?? '').isNotEmpty)
          Positioned(
            left: AppSpacing.md,
            bottom: AppSpacing.md,
            child: _buildLogo(),
          ),
      ],
    );
  }

  Widget _buildLogo() {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.canvas,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: AppShadows.float,
      ),
      clipBehavior: Clip.antiAlias,
      child: CustomNetworkImage(
        imageUrl: shop.avatarImage!,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
      ),
    );
  }

  Widget _buildOfferBadge() {
    final label =
        (shop.offerBadgeText != null && shop.offerBadgeText!.isNotEmpty)
            ? '${_offerTr('common.offer', 'Offer')} ${shop.offerBadgeText!}'
            : _offerTr('common.offers_available', 'Offers available');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.canvas,
        borderRadius: AppRadii.fullAll,
        boxShadow: AppShadows.float,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_offer_rounded,
              size: 12, color: AppColors.primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(bool isOpen) {
    final Color accent = isOpen
        ? const Color(0xFF15803D) // vivid green
        : const Color(0xFFDC2626); // vivid red
    final Color fill = isOpen
        ? const Color(0xFFDCFCE7)
        : const Color(0xFFFEE2E2);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: AppRadii.fullAll,
        border: Border.all(color: accent, width: 1.5),
        boxShadow: AppShadows.float,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isOpen ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 14,
            color: accent,
          ),
          const SizedBox(width: 5),
          Text(
            isOpen ? 'common.open_now'.tr() : 'common.closed_now'.tr(),
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessInfo() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.base),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            shop.name,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
              height: 1.25,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (shop.businessType.isNotEmpty && shop.businessType != 'General') ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              shop.businessType,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: AppColors.muted,
              ),
            ),
          ],
          if (shop.categories.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              shop.categories.take(3).join(' · '),
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.muted,
                fontWeight: FontWeight.w400,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (shop.location != null && shop.location!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  size: 14,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    shop.location!,
                    style: const TextStyle(
                      fontSize: 14,
                      color: AppColors.muted,
                      fontWeight: FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (shop.isAvailable == 1 &&
              shop.openingTime != null &&
              shop.closingTime != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                '${shop.openingTime!.substring(0, 5)} - ${shop.closingTime!.substring(0, 5)}',
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.mutedSoft,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
