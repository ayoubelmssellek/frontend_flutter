import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/pages/home/category_details_page.dart';
import 'package:food_app/providers/auth_providers.dart';

// Color Palette from Logo
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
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
    final businessOwnersAsync = ref.watch(businessOwnersProvider);

    return businessTypesAsync.when(
      loading: () => _buildBusinessTypesSkeleton(),
      // ✅ Show skeleton on error (network/timeout)
      error: (error, stack) => _buildBusinessTypesSkeleton(),
      data: (businessTypesResult) {
        return businessOwnersAsync.when(
          loading: () => _buildBusinessTypesSkeleton(),
          // ✅ Show skeleton on error (network/timeout)
          error: (error, stack) => _buildBusinessTypesSkeleton(),
          data: (businessOwnersResult) {
            // Check if both requests were successful
            if (businessTypesResult['success'] != true || businessOwnersResult['success'] != true) {
              // ✅ Show skeleton instead of hiding section
              return _buildBusinessTypesSkeleton();
            }

            // Safely extract data
            final backendBusinessTypes = businessTypesResult['data'] as List<dynamic>?;
            final backendBusinessOwners = businessOwnersResult['data'] as List<dynamic>?;

            if (backendBusinessTypes == null || backendBusinessOwners == null) {
              // ✅ Show skeleton instead of hiding section
              return _buildBusinessTypesSkeleton();
            }

            if (backendBusinessTypes.isEmpty) {
              return const SizedBox.shrink();
            }

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  // First Row - 3 items
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: _buildRowItems(context, backendBusinessTypes, 0, 3),
                  ),
                  const SizedBox(height: 12),
                  // Second Row - 3 items (or remaining items)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: _buildRowItems(context, backendBusinessTypes, 3, 6),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _buildRowItems(
    BuildContext context,
    List<dynamic> businessTypes, 
    int startIndex, 
    int endIndex
  ) {
    List<Widget> rowItems = [];
    
    for (int i = startIndex; i < endIndex && i < businessTypes.length; i++) {
      final businessType = businessTypes[i];
      final typeName = businessType['type_name']?.toString() ?? 'Unknown';
      final typeId = businessType['id'] as int?;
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
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CategoryDetailsPage(
                    categoryName: typeName,
                    businessTypeId: typeId,
                    categoryColor: primaryYellow,
                  ),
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
                    color: isSelected ? secondaryRed : greyText,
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