import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/restaurant_profile/restaurant_profile.dart';
import 'package:food_app/widgets/home_page/ShopCard.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:easy_localization/easy_localization.dart';

// Color Palette
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class CategoryDetailsPage extends ConsumerStatefulWidget {
  final String categoryName;
  final int businessTypeId;
  final Color categoryColor;

  const CategoryDetailsPage({
    super.key,
    required this.categoryName,
    required this.businessTypeId,
    required this.categoryColor,
  });

  @override
  ConsumerState<CategoryDetailsPage> createState() =>
      _CategoryDetailsPageState();
}

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class _CategoryDetailsPageState extends ConsumerState<CategoryDetailsPage> {
  void _navigateToShopPage(BuildContext context, Shop shop) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RestaurantProfile(shop: shop, business: null),
      ),
    );
  }

  List<Shop> _getBusinessesByType(List<dynamic> businessOwners) {
    return businessOwners
        .where((business) => business['business_type'] == widget.categoryName)
        .map((b) => Shop.fromJson(b))
        .where((shop) => shop.id != 0) // Filter out invalid shops
        .toList();
  }

  // ✅ ADDED: Translate category name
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
      return _tr('categories.parapharmacy_beauty', ' صحة وجمال  ');
    } else {
      // If no specific translation, return original name
      return categoryName;
    }
  }

  @override
  Widget build(BuildContext context) {
    final businessOwnersAsync = ref.watch(businessOwnersProvider);

    return Scaffold(
      backgroundColor: white,
      appBar: AppBar(
        // ✅ UPDATED: Use translated category name in AppBar
        title: Text(
          _translateCategoryName(widget.categoryName),
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: black,
          ),
        ),
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFFCFC000), Color(0xFFFFD600)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(25.0),
              bottomRight: Radius.circular(25.0),
            ),
          ),
        ),
        toolbarHeight: kToolbarHeight + 15, // Add 15px height
        elevation: 0,
        centerTitle: false,
        iconTheme: const IconThemeData(color: black),
      
      ),
      body: businessOwnersAsync.when(
        loading: () => _buildModernLoadingState(),
        error: (err, stack) => _buildModernErrorState(
          _tr(
            "category_details_page.Failed_to_load_businesses : $err",
            "Failed to load businesses : $err",
          ),
        ),
        data: (result) {
          if (result['success'] != true) {
            return _buildModernErrorState(
              _tr(
                "category_details_page.Failed_to_load_businesses",
                "Failed to load businesses",
              ),
            );
          }

          final backendBusinessOwners = result['data'] as List<dynamic>;
          final shops = _getBusinessesByType(backendBusinessOwners);

          if (shops.isEmpty) {
            return _buildModernEmptyState();
          }

          return _buildModernBusinessesList(context, shops);
        },
      ),
    );
  }

  Widget _buildModernBusinessesList(BuildContext context, List<Shop> shops) {
    return Column(
      children: [
        // Header with business count
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          decoration: BoxDecoration(
            color: white,
            boxShadow: [
              BoxShadow(
                color: lightGrey,
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
      
        ),

        // Businesses list
        Expanded(
          child: RefreshIndicator(
            backgroundColor: primaryYellow,
            color: white,
            onRefresh: () async {
              ref.invalidate(businessOwnersProvider);
              await ref.read(businessOwnersProvider.future);
            },
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: shops.length,
              itemBuilder: (context, index) {
                final shop = shops[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: ShopCard(
                    shop: shop,
                    onTap: () => _navigateToShopPage(context, shop),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildModernLoadingState() {
    return Column(
      children: [
        // Header skeleton
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: BoxDecoration(
            color: white,
            boxShadow: [
              BoxShadow(
                color: lightGrey,
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 120,
                height: 32,
                decoration: BoxDecoration(
                  color: lightGrey,
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              const Spacer(),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: lightGrey,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),

        // Businesses list skeleton
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: 6,
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Container(
                  height: 120,
                  decoration: BoxDecoration(
                    color: white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: lightGrey,
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      // Image skeleton
                      Container(
                        width: 100,
                        height: 100,
                        margin: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: lightGrey,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Title skeleton
                              Container(
                                width: 150,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 8),
                              // Rating skeleton
                              Container(
                                width: 80,
                                height: 14,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 8),
                              // Description skeleton
                              Container(
                                width: double.infinity,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 200,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const Spacer(),
                              // Status skeleton
                              Container(
                                width: 60,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: lightGrey,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildModernErrorState(String error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                color: secondaryRed.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.error_outline_rounded,
                size: 40,
                color: secondaryRed,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _tr("category_details_page.Something_went_wrong", "Something went wrong"),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: black,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              error,
              style: TextStyle(
                fontSize: 14,
                color: greyText,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () {
                ref.refresh(businessOwnersProvider);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                foregroundColor: white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 14,
                ),
                minimumSize: const Size(double.infinity, 50),
              ),
              child: Text(
                _tr("category_details_page.Try_Again", "Try Again"),
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                color: lightGrey,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.search_off_rounded,
                size: 50,
                color: greyText,
              ),
            ),
            const SizedBox(height: 24),
            // ✅ UPDATED: Use translated category name in empty state message
            Text(
              _tr("category_details_page.no_category_found", "لم يتم العثور على {category}")
                .replaceAll('{category}', _translateCategoryName(widget.categoryName)),
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: black,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _tr("category_details_page.We_couldn't_find_any_businesses_in_this_category", "We couldn't find any businesses in this category."),
              style: TextStyle(
                fontSize: 15,
                color: greyText,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              _tr("category_details_page.Please_check_back_later", "Please check back later."),
              style: TextStyle(fontSize: 14, color: greyText),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: secondaryRed,
                foregroundColor: white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 14,
                ),
                minimumSize: const Size(double.infinity, 50),
              ),
              child: Text(
                _tr("category_details_page.Go_Back", "Go Back"),
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }
}