import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';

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

    return Card(
      elevation: hasOffers ? 7 : 4,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: hasOffers
            ? const BorderSide(color: Color(0xFFE65100), width: 1.4)
            : BorderSide.none,
      ),
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image Section with Status
            _buildImageSection(),
            
            // Business Info Section
            _buildBusinessInfo(),
          ],
        ),
      ),
    );
  }

  Widget _buildImageSection() {
    final hasOffers = shop.hasActiveOffers;

    return Stack(
      children: [
        // Main Cover Image
        Container(
          height: 140,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
            ),
            child: CustomNetworkImage(
              imageUrl: shop.coverImage ?? shop.avatarImage ?? '',
              width: double.infinity,
              height: 140,
              fit: BoxFit.cover,
            ),
          ),
        ),
        
        // Status Badge - Top Right
        Positioned(
          top: 12,
          right: 12,
          child: _buildStatusBadge(shop.isOpen),
        ),

        if (hasOffers)
          Positioned(
            top: 12,
            left: 12,
            child: _buildOfferBadge(),
          ),
      ],
    );
  }

  Widget _buildOfferBadge() {
    final label = (shop.offerBadgeText != null && shop.offerBadgeText!.isNotEmpty)
        ? '${'common.offers'.tr() == 'common.offers' ? 'Offer' : 'common.offers'.tr()} ${shop.offerBadgeText!}'
        : ('common.offers'.tr() == 'common.offers' ? 'Offers available' : 'common.offers'.tr());

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF8F00), Color(0xFFE65100)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.24),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_offer_rounded, size: 13, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(bool isOpen) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isOpen ? Colors.green : Colors.red,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.2),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            isOpen ? 'common.open_now'.tr() : 'common.closed_now'.tr(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessInfo() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Business Name and Rating Row
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Business Name
              Expanded(
                child: Text(
                  shop.name,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                    height: 1.2,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              
              const SizedBox(width: 12),
            ],
          ),
          
          const SizedBox(height: 8),
          
          // Business Type
          if (shop.businessType.isNotEmpty && shop.businessType != 'General')
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _getBusinessTypeColor(shop.businessType).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  shop.businessType,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _getBusinessTypeColor(shop.businessType),
                  ),
                ),
              ),
            ),

          // Categories (if available)
          if (shop.categories.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: shop.categories.take(3).map((category) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      category,
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          
          // Location
          if (shop.location != null && shop.location!.isNotEmpty)
            Row(
              children: [
                Icon(
                  Icons.location_on_rounded,
                  size: 16,
                  color: Colors.grey.shade600,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    shop.location!,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w500,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

          // ✅ UPDATED: Opening Hours - Only show if shop.isAvailable is true
          // Hide when owner manually closed the shop (is_available = false)
          if (shop.isAvailable == 1 && 
              shop.openingTime != null && 
              shop.closingTime != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(
                    Icons.access_time_rounded,
                    size: 14,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${shop.openingTime!.substring(0, 5)} - ${shop.closingTime!.substring(0, 5)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // Business type color generator
  Color _getBusinessTypeColor(String businessType) {
    final type = businessType.toLowerCase().trim();

    switch (type) {
      case 'food':
        return Colors.deepOrange;
      case 'para & beauty':
        return const Color.fromARGB(255, 39, 215, 218);
      case 'prafume':
        return Colors.pinkAccent;
      case 'gifts':
        return Colors.teal;
      default:
        // fallback for unknown types
        final colors = [
          Colors.blue,
          Colors.green,
          Colors.indigo,
          Colors.cyan,
          Colors.lime,
          Colors.amber,
          Colors.brown,
        ];
        final index = businessType.hashCode.abs() % colors.length;
        return colors[index];
    }
  }
}