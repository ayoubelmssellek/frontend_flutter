import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
      error: (error, stack) {
        return SizedBox(
          height: 120,
          child: Center(
            child: Text(
              'Error loading categories',
              style: TextStyle(
                color: secondaryRed,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        );
      },
      data: (businessTypesResult) {
        return businessOwnersAsync.when(
          loading: () => _buildBusinessTypesSkeleton(),
          error: (error, stack) {
            return SizedBox(
              height: 120,
              child: Center(
                child: Text(
                  'Error loading businesses',
                  style: TextStyle(
                    color: secondaryRed,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            );
          },
          data: (businessOwnersResult) {
            // Check if both requests were successful
            if (businessTypesResult['success'] != true || businessOwnersResult['success'] != true) {
              return SizedBox(
                height: 120,
                child: Center(
                  child: Text(
                    'Failed to load data',
                    style: TextStyle(
                      color: secondaryRed,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              );
            }

            // Safely extract data
            final backendBusinessTypes = businessTypesResult['data'] as List<dynamic>?;
            final backendBusinessOwners = businessOwnersResult['data'] as List<dynamic>?;

            if (backendBusinessTypes == null || backendBusinessOwners == null) {
              return SizedBox(
                height: 120,
                child: Center(
                  child: Text(
                    'No data available',
                    style: TextStyle(
                      color: greyText,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              );
            }

            if (backendBusinessTypes.isEmpty) {
              return SizedBox(
                height: 120,
                child: Center(
                  child: Text(
                    'No categories available',
                    style: TextStyle(
                      color: greyText,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              );
            }

            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                children: [
                  // First Row - 3 items
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: _buildRowItems(context, backendBusinessTypes, 0, 3), // Pass context here
                  ),
                  const SizedBox(height: 16),
                  // Second Row - 3 items (or remaining items)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: _buildRowItems(context, backendBusinessTypes, 3, 6), // Pass context here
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
    BuildContext context, // Add context as first parameter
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
        rowItems.add(const SizedBox(width: 90)); // Empty space for missing item
        continue;
      }

      rowItems.add(
        SizedBox(
          width: 90, // Fixed width for each item
          child: GestureDetector(
            onTap: () {
              onBusinessTypeSelected(typeName);
              Navigator.push(
                context, // Now context is available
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
                // Category Image Container - Increased size
                Container(
                  width: 80, // Increased from 60
                  height: 80, // Increased from 60
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20), // Increased from 16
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
                    borderRadius: BorderRadius.circular(18), // Increased from 14
                    child: Stack(
                      children: [
                        // Category Image
                        if (typeImage != null && typeImage.isNotEmpty)
                          CustomNetworkImage(
                            imageUrl: typeImage,
                            width: 76, // Increased from 56
                            height: 76, // Increased from 56
                            fit: BoxFit.cover,
                            placeholder: 'default',
                          )
                        else
                          Center(
                            child: Icon(
                              _getCategoryIcon(typeName),
                              size: 36, // Increased from 28
                              color: isSelected ? secondaryRed : greyText,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8), // Increased from 6
                
                // Category Name
                Text(
                  typeName,
                  style: TextStyle(
                    fontSize: 13, // Increased from 12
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
      rowItems.add(const SizedBox(width: 90));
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(3, (index) => SizedBox(
              width: 90,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: lightGrey,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 60,
                    height: 12,
                    decoration: BoxDecoration(
                      color: lightGrey,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            )),
          ),
          const SizedBox(height: 16),
          // Second Row Skeleton
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(3, (index) => SizedBox(
              width: 90,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: lightGrey,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    width: 60,
                    height: 12,
                    decoration: BoxDecoration(
                      color: lightGrey,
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

  // Helper function to get icon for category
  IconData _getCategoryIcon(String categoryName) {
    final lowerName = categoryName.toLowerCase();
    
    if (lowerName.contains('restaurant') || lowerName.contains('food') || lowerName.contains('meal')) {
      return Icons.restaurant_rounded;
    } else if (lowerName.contains('cafe') || lowerName.contains('coffee') || lowerName.contains('tea')) {
      return Icons.local_cafe_rounded;
    } else if (lowerName.contains('bakery') || lowerName.contains('bread') || lowerName.contains('pastry')) {
      return Icons.bakery_dining_rounded;
    } else if (lowerName.contains('supermarket') || lowerName.contains('grocery') || lowerName.contains('market')) {
      return Icons.shopping_cart_rounded;
    } else if (lowerName.contains('pharmacy') || lowerName.contains('drug') || lowerName.contains('medical')) {
      return Icons.local_pharmacy_rounded;
    } else if (lowerName.contains('electronics') || lowerName.contains('tech')) {
      return Icons.computer_rounded;
    } else if (lowerName.contains('clothing') || lowerName.contains('fashion') || lowerName.contains('apparel')) {
      return Icons.checkroom_rounded;
    } else if (lowerName.contains('book') || lowerName.contains('stationery')) {
      return Icons.menu_book_rounded;
    } else if (lowerName.contains('flower') || lowerName.contains('florist')) {
      return Icons.local_florist_rounded;
    } else if (lowerName.contains('hardware') || lowerName.contains('tool')) {
      return Icons.handyman_rounded;
    } else if (lowerName.contains('cosmetic') || lowerName.contains('beauty')) {
      return Icons.spa_rounded;
    } else if (lowerName.contains('sport') || lowerName.contains('fitness')) {
      return Icons.sports_rounded;
    } else if (lowerName.contains('toy') || lowerName.contains('game')) {
      return Icons.toys_rounded;
    } else if (lowerName.contains('jewelry') || lowerName.contains('jewellery')) {
      return Icons.diamond_rounded;
    } else {
      return Icons.storefront_rounded;
    }
  }
}