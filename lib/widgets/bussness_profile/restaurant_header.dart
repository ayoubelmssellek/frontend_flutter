// lib/pages/restaurant_profile/widgets/restaurant_header.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/widgets/favorites/favorite_heart_button.dart';
import 'package:share_plus/share_plus.dart';

class RestaurantHeader extends ConsumerWidget {
  final Shop shop;
  final bool showHeader;
  final VoidCallback? onShare;
  final VoidCallback? onSearch;

  const RestaurantHeader({
    super.key,
    required this.shop,
    required this.showHeader,
    this.onShare,
    this.onSearch,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _buildCoverSection(context);
  }

  String _buildStoreShareUrl() {
    return 'https://uniqque.online/open/${shop.id}';
  }

  Future<void> _shareStore(BuildContext context) async {
    if (onShare != null) {
      onShare!();
      return;
    }

    final shareUrl = _buildStoreShareUrl();
    final shareText = '${shop.name}\n$shareUrl';
    await Share.share(
      shareText,
      subject: shop.name,
      sharePositionOrigin: _sharePositionOrigin(context),
    );
  }

  Rect _sharePositionOrigin(BuildContext context) {
    final renderObject = context.findRenderObject();
    if (renderObject is RenderBox &&
        renderObject.hasSize &&
        renderObject.size.width > 0 &&
        renderObject.size.height > 0) {
      return renderObject.localToGlobal(Offset.zero) & renderObject.size;
    }

    final fallbackSize = MediaQuery.maybeOf(context)?.size ?? const Size(1, 1);
    return Rect.fromLTWH(fallbackSize.width / 2, fallbackSize.height / 2, 1, 1);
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
              icon: const Icon(Icons.arrow_back, color: Colors.white, size: 22),
              padding: EdgeInsets.zero,
              onPressed: () => Navigator.pop(context),
            ),
          ),
        ),

        Positioned(
          top: MediaQuery.of(context).padding.top + 8,
          right: 16,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FavoriteHeartButton(
                type: 'store',
                id: shop.id,
                title: shop.name,
                image: (shop.avatarImage != null &&
                        shop.avatarImage!.isNotEmpty)
                    ? shop.avatarImage
                    : shop.coverImage,
                backgroundColor: Colors.black.withOpacity(0.6),
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              if (onSearch != null) ...[
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.6),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    tooltip: 'Search',
                    icon: const Icon(
                      Icons.search_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: onSearch,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.6),
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(Icons.share, color: Colors.white, size: 22),
                  padding: EdgeInsets.zero,
                  onPressed: () => _shareStore(context),
                ),
              ),
            ],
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
