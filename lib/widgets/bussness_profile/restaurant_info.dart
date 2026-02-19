// lib/pages/restaurant_profile/widgets/restaurant_info.dart
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/models/shop_model.dart';

class RestaurantInfo extends StatelessWidget {
  final Shop shop;
  final bool showHeader;

  const RestaurantInfo({
    super.key,
    required this.shop,
    required this.showHeader,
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