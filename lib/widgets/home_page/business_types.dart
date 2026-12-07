import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/services/home_snap_cache.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class BusinessTypesSection extends ConsumerWidget {
  final String selectedBusinessType;
  final Function(String) onBusinessTypeSelected;

  const BusinessTypesSection({
    super.key,
    required this.selectedBusinessType,
    required this.onBusinessTypeSelected,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final businessTypesAsync = ref.watch(businessTypesProvider);

    return businessTypesAsync.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => _buildBusinessTypesSkeleton(),
      error: (error, stack) => _buildEmptyTypes(),
      data: (businessTypesResult) {
        final backendBusinessTypes =
            businessTypesResult['data'] as List<dynamic>?;
        if (businessTypesResult['success'] == true &&
            backendBusinessTypes != null &&
            backendBusinessTypes.isNotEmpty) {
          return _buildTypesGrid(context, ref, backendBusinessTypes);
        }
        return _buildEmptyTypes();
      },
    );
  }

  Widget _buildTypesGrid(
    BuildContext context,
    WidgetRef ref,
    List<dynamic> backendBusinessTypes,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: _buildRowItems(context, ref, backendBusinessTypes, 0, 3),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: _buildRowItems(context, ref, backendBusinessTypes, 3, 6),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildRowItems(
    BuildContext context,
    WidgetRef ref,
    List<dynamic> businessTypes,
    int startIndex,
    int endIndex,
  ) {
    List<Widget> rowItems = [];
    
    for (int i = startIndex; i < endIndex && i < businessTypes.length; i++) {
      final businessType = businessTypes[i];
      final typeName = businessType['type_name']?.toString() ?? 'Unknown';
      final typeId = businessType['id'] is int
          ? businessType['id'] as int
          : int.tryParse(businessType['id']?.toString() ?? '');
      final typeImage = businessType['type_image']?.toString();
      final isSelected = selectedBusinessType == typeName;

      if (typeId == null) {
        rowItems.add(const SizedBox(width: 85));
        continue;
      }

      rowItems.add(
        SizedBox(
          width: 85,
          child: GestureDetector(
            onTap: () {
              onBusinessTypeSelected(typeName);
              unawaited(
                openMarketTypeOrUniqqueMarket(
                  context: context,
                  ref: ref,
                  typeName: typeName,
                  typeId: typeId,
                  categoryColor: primaryYellow,
                ),
              );
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Category Image Container
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: white,
                    boxShadow: [
                      BoxShadow(
                        color: black.withOpacity(0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                    border: Border.all(
                      color: isSelected ? secondaryRed : lightGrey,
                      width: isSelected ? 2.5 : 1.5,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Stack(
                      children: [
                        // Category Image
                        if (typeImage != null && typeImage.isNotEmpty)
                          CustomNetworkImage(
                            imageUrl: typeImage,
                            width: 76,
                            height: 76,
                            fit: BoxFit.cover,
                            placeholder: 'default',
                            calmPlaceholder: true,
                          )
                        else
                          Center(
                            child: Icon(
                              _getCategoryIcon(typeName),
                              size: 36,
                              color: isSelected ? secondaryRed : greyText,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                
                // Category Name - WITH TRANSLATION
                Text(
                  _translateCategoryName(typeName),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected ? AppColors.navy : greyText,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      );
    }
    
    // Fill remaining spaces if we have less than 3 items in this row
    while (rowItems.length < 3) {
      rowItems.add(const SizedBox(width: 85));
    }
    
    return rowItems;
  }

  Widget _buildEmptyTypes() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        _tr('home_page.no_categories', 'No categories yet'),
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: greyText,
        ),
      ),
    );
  }

  Widget _buildBusinessTypesSkeleton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          // First Row Skeleton
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(3, (index) => SizedBox(
              width: 85,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: lightGrey.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 60,
                    height: 12,
                    decoration: BoxDecoration(
                      color: lightGrey.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            )),
          ),
          const SizedBox(height: 12),
          // Second Row Skeleton
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(3, (index) => SizedBox(
              width: 85,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: lightGrey.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 60,
                    height: 12,
                    decoration: BoxDecoration(
                      color: lightGrey.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            )),
          ),
        ],
      ),
    );  
  }

  // ✅ ADDED: Translate category names (Simplified for your categories)
  String _translateCategoryName(String categoryName) {
    final lowerName = categoryName.toLowerCase();
    
    // Your specific categories
    if (lowerName.contains('restaurant') || lowerName.contains('food') || lowerName.contains('meal')) {
      return _tr('categories.restaurants', 'مطاعم');
    } else if (lowerName.contains('shop') || lowerName.contains('store') || lowerName.contains('boutique')) {
      return _tr('categories.shop', 'متجر');
    } else if (lowerName.contains('electronic') || lowerName.contains('electronics') || lowerName.contains('tech')) {
      return _tr('categories.electronics', 'إلكترونيات');
    } else if (lowerName.contains('supermarket') || lowerName.contains('grocery') || lowerName.contains('groceries')) {
      return _tr('categories.supermarket', 'سوبرماركت');
    } else if (lowerName.contains('gift') || lowerName.contains('present')) {
      return _tr('categories.gifts', 'هدايا');
    } else if (lowerName.contains('para') || lowerName.contains('parapharmacy') || 
               lowerName.contains('beauty') || lowerName.contains('beuty') ||
               lowerName.contains('cosmetic')) {
      return _tr('categories.parapharmacy_beauty', 'بارافارمسي & تجميل');
    } else {
      // If no specific translation, return original name
      return categoryName;
    }
  }

  // Helper function to get icon for category
  IconData _getCategoryIcon(String categoryName) {
    final lowerName = categoryName.toLowerCase();
    
    if (lowerName.contains('restaurant') || lowerName.contains('food') || lowerName.contains('meal')) {
      return Icons.restaurant_rounded;
    } else if (lowerName.contains('shop') || lowerName.contains('store') || lowerName.contains('boutique')) {
      return Icons.storefront_rounded;
    } else if (lowerName.contains('electronic') || lowerName.contains('electronics') || lowerName.contains('tech')) {
      return Icons.computer_rounded;
    } else if (lowerName.contains('supermarket') || lowerName.contains('grocery') || lowerName.contains('groceries')) {
      return Icons.shopping_cart_rounded;
    } else if (lowerName.contains('gift') || lowerName.contains('present')) {
      return Icons.card_giftcard_rounded;
    } else if (lowerName.contains('para') || lowerName.contains('parapharmacy') || 
               lowerName.contains('beauty') || lowerName.contains('beuty') ||
               lowerName.contains('cosmetic')) {
      return Icons.local_pharmacy_rounded;
    } else {
      return Icons.storefront_rounded;
    }
  }
}