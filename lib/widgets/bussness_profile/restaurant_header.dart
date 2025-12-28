// lib/pages/restaurant_profile/widgets/restaurant_header.dart
import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';

class RestaurantHeader extends StatelessWidget {
  final Shop shop;
  final bool showHeader;

  const RestaurantHeader({
    super.key,
    required this.shop,
    required this.showHeader,
  });

  @override
  Widget build(BuildContext context) {
    return _buildCoverSection(context);
  }

  Widget _buildCoverSection(BuildContext context) {
    return Stack(
      children: [
        // Cover Image
        SizedBox(
          height: 220,
          width: double.infinity,
          child: CustomNetworkImage(
            imageUrl: shop.coverImage,
            width: double.infinity,
            height: 220,
            fit: BoxFit.cover,
            placeholder: 'cover',
          ),
        ),
        
        // Gradient Overlay
        Container(
          height: 220,
          width: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withOpacity(0.4),
                Colors.transparent,
                Colors.black.withOpacity(0.7),
              ],
            ),
          ),
        ),
        
        // Back Button
        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          left: 16,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.6),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              icon: const Icon(
                Icons.arrow_back,
                color: Colors.white,
                size: 22,
              ),
              padding: EdgeInsets.zero,
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),
        
        // Restaurant Info (Logo + Name)
        Positioned(
          bottom: 16,
          left: 16,
          right: 16,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Restaurant Logo
              Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.white, width: 4),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: CustomNetworkImage(
                    imageUrl: shop.avatarImage ?? shop.coverImage ?? '',
                    width: 90,
                    height: 90,
                    fit: BoxFit.cover,
                    placeholder: 'avatar',
                  ),
                ),
              ),
              
              const SizedBox(width: 16),
              
              // Restaurant Name
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    shop.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      shadows: [
                        Shadow(
                          blurRadius: 8,
                          color: Colors.black,
                          offset: Offset(0, 2),
                        ),
                      ],
                      letterSpacing: 0.3,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}