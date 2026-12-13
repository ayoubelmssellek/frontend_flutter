// lib/pages/restaurant_profile/widgets/restaurant_info.dart
import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/whole_dirham.dart';

class RestaurantInfo extends StatefulWidget {
  final Shop shop;
  final bool showHeader;
  final List<Map<String, dynamic>> activeOffers;
  final bool showLocation;

  const RestaurantInfo({
    super.key,
    required this.shop,
    required this.showHeader,
    this.activeOffers = const <Map<String, dynamic>>[],
    this.showLocation = true,
  });

  @override
  State<RestaurantInfo> createState() => _RestaurantInfoState();
}

class _RestaurantInfoState extends State<RestaurantInfo> {
  final ScrollController _offersScrollController = ScrollController();
  Timer? _autoScrollTimer;
  int _scrollDirection = 1;

  @override
  void initState() {
    super.initState();
    _setupAutoScroll();
  }

  @override
  void didUpdateWidget(covariant RestaurantInfo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeOffers.length != widget.activeOffers.length ||
        oldWidget.showHeader != widget.showHeader) {
      _setupAutoScroll();
    }
  }

  void _setupAutoScroll() {
    _autoScrollTimer?.cancel();

    if (!widget.showHeader || widget.activeOffers.length <= 1) {
      return;
    }

    _scrollDirection = 1;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      _autoScrollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (!mounted || !_offersScrollController.hasClients) return;

        final position = _offersScrollController.position;
        final max = position.maxScrollExtent;
        if (max <= 0) return;

        final current = position.pixels;
        const step = 260.0;
        double target = current + (_scrollDirection * step);

        if (target >= max) {
          target = max;
          _scrollDirection = -1;
        } else if (target <= 0) {
          target = 0;
          _scrollDirection = 1;
        }

        _offersScrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 550),
          curve: Curves.easeInOut,
        );
      });
    });
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _offersScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      height: widget.showHeader ? null : 0,
      child: widget.showHeader ? _buildInfoContent() : const SizedBox.shrink(),
    );
  }

  Widget _buildInfoContent() {
    final isOpen = widget.shop.isOpen;
    
    return Container(
      padding: const EdgeInsets.all(20),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Open/Closed Status and Hours
          Row(
            children: [
              Builder(
                builder: (context) {
                  final Color accent = isOpen
                      ? const Color(0xFF15803D)
                      : const Color(0xFFDC2626);
                  final Color fill = isOpen
                      ? const Color(0xFFDCFCE7)
                      : const Color(0xFFFEE2E2);
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: fill,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: accent, width: 1.75),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isOpen
                              ? Icons.check_circle_rounded
                              : Icons.cancel_rounded,
                          size: 16,
                          color: accent,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isOpen
                              ? "common.open_now".tr()
                              : "common.closed_now".tr(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: accent,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              // ✅ UPDATED: Only show opening hours if shop.isAvailable == 1
              // Hidden when owner manually closed shop (is_available = 0)
              if (widget.shop.isAvailable == 1) ...[
                const SizedBox(width: 12),
                const Icon(
                  Icons.access_time_rounded,
                  size: 16,
                  color: Colors.grey,
                ),
                const SizedBox(width: 4),
                Text(
                  '${_formatTime(widget.shop.openingTime) ?? '09:00'} - ${_formatTime(widget.shop.closingTime) ?? '23:00'}',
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
          if (widget.shop.description != null && widget.shop.description!.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              widget.shop.description!,
              style: TextStyle(
                color: Colors.grey.shade600,
                fontSize: 14,
                height: 1.6,
                letterSpacing: 0.2,
              ),
            ),
          ],

          // Active offers summary in store info.
          if (widget.activeOffers.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(
                  Icons.local_offer_rounded,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  'common.offers'.tr(),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '(${widget.activeOffers.length})',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              controller: _offersScrollController,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (int i = 0; i < widget.activeOffers.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    _buildOfferLine(widget.activeOffers[i]),
                  ],
                ],
              ),
            ),
          ],
          
          // Location
          if (widget.showLocation &&
              widget.shop.location != null &&
              widget.shop.location!.isNotEmpty) ...[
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
                    widget.shop.location!,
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

    String subtitle;
    if (type == 'percent') {
      subtitle = '${value.toStringAsFixed(0)}% ${'common.discount'.tr()}';
    } else if (type == 'fixed') {
      subtitle =
          '${value.mad} ${'common.currency'.tr()} ${'common.discount'.tr()}';
    } else {
      subtitle = type.isNotEmpty ? type : 'common.special_offer'.tr();
    }

    // Detect offer target type to show appropriate badge
    final targetInfo = _getOfferTargetInfo(offer);
    final targetTypeLabel = targetInfo['label'] as String;
    final targetTypeColor = targetInfo['color'] as Color;
    final targetTypeIcon = targetInfo['icon'] as IconData;
    final targetName = targetInfo['targetName']?.toString();
    final bool showOwnerBadge = targetInfo['showOwnerBadge'] == true;
    final String scopeText = _buildScopeText(
      label: targetTypeLabel,
      targetName: targetName,
      isOwner: showOwnerBadge,
    );
    final String? untilText = _formatOfferEnd(offer['ends_at']?.toString());

    return Container(
      constraints: const BoxConstraints(minWidth: 230, maxWidth: 280),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary.withOpacity(0.10),
            AppColors.primary.withOpacity(0.06),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.primary.withOpacity(0.24),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withOpacity(0.10),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: AppColors.primary.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.local_offer_rounded,
                  size: 14,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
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
            ],
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: 13,
                color: AppColors.primary,
                fontWeight: FontWeight.w800,
            ),
          ),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  targetTypeIcon,
                  size: 12,
                  color: targetTypeColor,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    scopeText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade800,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                ),
              ],
            ),
            if (untilText != null && untilText.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 12,
                    color: Colors.grey.shade600,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      untilText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }

    String _buildScopeText({
      required String label,
      required String? targetName,
      required bool isOwner,
    }) {
      if (isOwner) {
        return 'restaurant_offers.applies_entire_store'.tr();
      }

      final name = (targetName ?? '').trim();
      if (name.isEmpty) {
        return 'restaurant_offers.applies_to'.tr(namedArgs: {'target': label});
      }

      return 'restaurant_offers.applies_to_named'.tr(
        namedArgs: {'target': label, 'name': name},
      );
    }

    String? _formatOfferEnd(String? iso) {
      if (iso == null || iso.trim().isEmpty) return null;

      final parsed = DateTime.tryParse(iso);
      if (parsed == null) return null;

      final d = parsed.toLocal();
      final two = (int v) => v.toString().padLeft(2, '0');
      final dateText =
        '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
      return 'restaurant_offers.valid_until'.tr(namedArgs: {'date': dateText});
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
        'label': 'common.store'.tr(),
        'color': const Color(0xFF22B14C), // Green
        'icon': Icons.store_rounded,
        'targetName': widget.shop.name,
        'showOwnerBadge': true,
      };
    }

    final target = targets.first;
    if (target is! Map) {
      return {
        'label': 'common.store'.tr(),
        'color': const Color(0xFF22B14C),
        'icon': Icons.store_rounded,
        'targetName': widget.shop.name,
        'showOwnerBadge': true,
      };
    }

    final targetMap = Map<String, dynamic>.from(target);
    final targetType =
        (targetMap['target_type'] as String?)?.toLowerCase() ?? 'listing';

    switch (targetType) {
      case 'owner':
        final ownerMap = targetMap['business_owner'];
        final ownerName = ownerMap is Map
            ? (ownerMap['business_name']?.toString().trim() ?? '')
            : '';
        return {
          'label': 'common.store'.tr(),
          'color': const Color(0xFF22B14C), // Green
          'icon': Icons.store_rounded,
          'targetName': ownerName.isNotEmpty ? ownerName : widget.shop.name,
          'showOwnerBadge': true,
        };
      case 'category':
        final categoryMap = targetMap['category'];
        final categoryName = categoryMap is Map
            ? (categoryMap['name']?.toString().trim() ?? '')
            : '';
        return {
          'label': 'common.category'.tr(),
          'color': const Color(0xFF0078D4), // Blue
          'icon': Icons.category_rounded,
          'targetName': categoryName.isNotEmpty ? categoryName : null,
          'showOwnerBadge': false,
        };
      case 'pack':
        final packMap = targetMap['pack'];
        final packName = packMap is Map
            ? (packMap['pack_name']?.toString().trim().isNotEmpty == true
                ? packMap['pack_name'].toString().trim()
                : (packMap['name']?.toString().trim() ?? ''))
            : '';
        return {
          'label': 'common.pack'.tr(),
          'color': const Color(0xFF9C27B0), // Purple
          'icon': Icons.card_giftcard,
          'targetName': packName.isNotEmpty ? packName : null,
          'showOwnerBadge': false,
        };
      case 'listing':
      default:
        final listingMap = targetMap['owner_product_listing'];
        final productMap =
            listingMap is Map ? listingMap['product'] : null;
        final productName = productMap is Map
            ? (productMap['name']?.toString().trim() ?? '')
            : '';
        return {
          'label': 'common.product'.tr(),
          'color': const Color(0xFFF39C12), // Orange
          'icon': Icons.shopping_bag_rounded,
          'targetName': productName.isNotEmpty ? productName : null,
          'showOwnerBadge': false,
        };
    }
  }

  // Helper method to format time (remove seconds if present)
  String? _formatTime(String? time) {
    if (time == null || !time.contains(':')) return null;
    
    // If time includes seconds (e.g., "08:00:00"), remove them
    if (time.length > 5) {
      return time.substring(0, 5);
    }
    
    return time;
  }
}