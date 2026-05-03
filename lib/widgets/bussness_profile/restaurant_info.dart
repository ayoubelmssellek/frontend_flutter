// lib/pages/restaurant_profile/widgets/restaurant_info.dart
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/models/shop_model.dart';

class RestaurantInfo extends StatelessWidget {
  final Shop shop;
  final bool showHeader;
  final List<Map<String, dynamic>> activeOffers;

  const RestaurantInfo({
    super.key,
    required this.shop,
    required this.showHeader,
    this.activeOffers = const <Map<String, dynamic>>[],
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: showHeader ? null : 0,
      child: showHeader ? _buildInfoContent() : const SizedBox.shrink(),
    );
  }

  Widget _buildInfoContent() {
    final isOpen = shop.isOpen;
    
    return Container(
      padding: const EdgeInsets.all(20),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Open/Closed Status and Hours
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isOpen 
                      ? Colors.green.withOpacity(0.1)
                      : Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isOpen 
                        ? Colors.green
                        : Colors.red.shade300,
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      isOpen ? Icons.check_circle : Icons.cancel,
                      size: 14,
                      color: isOpen 
                          ? Colors.green
                          : Colors.red.shade600,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      isOpen ? "common.open_now".tr() : "common.closed_now".tr(),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isOpen 
                            ? Colors.green
                            : Colors.red.shade600,
                      ),
                    ),
                  ],
                ),
              ),
              // ✅ UPDATED: Only show opening hours if shop.isAvailable == 1
              // Hidden when owner manually closed shop (is_available = 0)
              if (shop.isAvailable == 1) ...[
                const SizedBox(width: 12),
                const Icon(
                  Icons.access_time_rounded,
                  size: 16,
                  color: Colors.grey,
                ),
                const SizedBox(width: 4),
                Text(
                  '${_formatTime(shop.openingTime) ?? '09:00'} - ${_formatTime(shop.closingTime) ?? '23:00'}',
                  style: TextStyle(
                    color: Colors.grey.shade700,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ],
          ),
          
          // Description
          if (shop.description != null && shop.description!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              shop.description!,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 14,
                height: 1.6,
                letterSpacing: 0.2,
              ),
            ),
          ],

          // Active offers summary in store info.
          if (activeOffers.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(
                  Icons.local_offer_rounded,
                  size: 16,
                  color: Color(0xFFC63232),
                ),
                const SizedBox(width: 6),
                Text(
                  'common.offers'.tr(),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFC63232),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '(${activeOffers.length})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 108,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: activeOffers.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  return _buildOfferLine(activeOffers[index]);
                },
              ),
            ),
          ],
          
          // Location
          if (shop.location != null && shop.location!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  size: 16,
                  color: Colors.grey,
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildOfferLine(Map<String, dynamic> offer) {
    final name = (offer['name'] ?? 'Offer').toString();
    final type = (offer['type'] ?? '').toString();
    final value = double.tryParse(offer['value']?.toString() ?? '0') ?? 0;
    final categoryName = _normalizeOfferScopeValue(offer['category_name']);
    final productsName = _normalizeOfferScopeValue(offer['products_name']);

    String subtitle;
    if (type == 'percent') {
      subtitle = '${value.toStringAsFixed(0)}% ${'common.discount'.tr()}';
    } else if (type == 'fixed') {
      subtitle =
          '${value.toStringAsFixed(2)} ${'common.currency'.tr()} ${'common.discount'.tr()}';
    } else {
      subtitle = type.isNotEmpty ? type : 'common.special_offer'.tr();
    }

    // Detect offer target type to show appropriate badge
    final targetInfo = _getOfferTargetInfo(offer);
    final targetTypeLabel = targetInfo['label'] as String;
    final targetTypeColor = targetInfo['color'] as Color;
    final targetTypeIcon = targetInfo['icon'] as IconData;

    return Container(
      width: 250,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFC63232).withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFFC63232).withOpacity(0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          // Offer name and type badge
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // Type badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: BoxDecoration(
                  color: targetTypeColor.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: targetTypeColor.withOpacity(0.3),
                    width: 0.5,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      targetTypeIcon,
                      size: 10,
                      color: targetTypeColor,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      targetTypeLabel,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        color: targetTypeColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Discount amount
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey.shade700,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (categoryName != null && categoryName.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Category: $categoryName',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (productsName != null && productsName.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              'Product: $productsName',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  String? _normalizeOfferScopeValue(dynamic value) {
    if (value == null) return null;

    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    if (value is List) {
      final parts = value
          .map((e) => e?.toString().trim() ?? '')
          .where((e) => e.isNotEmpty)
          .toList();
      if (parts.isEmpty) return null;
      return parts.join(', ');
    }

    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  /// Analyzes offer target to determine its scope:
  /// - owner: Store-wide offer (entire restaurant)
  /// - category: Category-level discount
  /// - listing: Single product or pack discount
  /// - pack: Pack-specific discount
  Map<String, dynamic> _getOfferTargetInfo(Map<String, dynamic> offer) {
    final targets = offer['targets'] as List<dynamic>?;
    
    // Default to store-wide if no targets
    if (targets == null || targets.isEmpty) {
      return {
        'label': 'Store',
        'color': const Color(0xFF22B14C), // Green
        'icon': Icons.store_rounded,
      };
    }

    final targetType = (targets[0]['target_type'] as String?)?.toLowerCase() ?? 'listing';

    switch (targetType) {
      case 'owner':
        return {
          'label': 'Store',
          'color': const Color(0xFF22B14C), // Green
          'icon': Icons.store_rounded,
        };
      case 'category':
        return {
          'label': 'Category',
          'color': const Color(0xFF0078D4), // Blue
          'icon': Icons.category_rounded,
        };
      case 'pack':
        return {
          'label': 'Pack',
          'color': const Color(0xFF9C27B0), // Purple
          'icon': Icons.card_giftcard,
        };
      case 'listing':
      default:
        return {
          'label': 'Product',
          'color': const Color(0xFFF39C12), // Orange
          'icon': Icons.shopping_bag_rounded,
        };
    }
  }

  // Helper method to format time (remove seconds if present)
  String? _formatTime(String? time) {
    if (time == null) return null;
    
    // If time includes seconds (e.g., "08:00:00"), remove them
    if (time.length > 5) {
      return time.substring(0, 5);
    }
    
    return time;
  }
}