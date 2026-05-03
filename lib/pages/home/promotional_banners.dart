// lib/widgets/home_page/promotional_banners.dart
// ✅ API ONLY - Section hidden until banners arrive, then shows smoothly

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/providers/promotional_banners_provider/promotional_banners_providers.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);
const int _defaultBannerSeconds = 5;
const int _storeBannerSeconds = 8;

class BannerItem {
  final int? id;
  final int? storeId;
  final String imageUrl;
  final int duration;
  final int displayOrder;

  BannerItem({
    this.id,
    this.storeId,
    required this.imageUrl,
    required this.duration,
    required this.displayOrder,
  });
}

class PromotionalBannersSection extends ConsumerStatefulWidget {
  const PromotionalBannersSection({super.key});

  @override
  ConsumerState<PromotionalBannersSection> createState() =>
      _PromotionalBannersSectionState();
}

class _PromotionalBannersSectionState
    extends ConsumerState<PromotionalBannersSection> {
  int _currentIndex = 0;
  final CarouselSliderController _carouselController =
      CarouselSliderController();
  List<BannerItem> _banners = [];
  Timer? _autoPlayTimer;

  @override
  void dispose() {
    _autoPlayTimer?.cancel();
    super.dispose();
  }

  void _startAutoPlay() {
    _autoPlayTimer?.cancel();
    if (_banners.isEmpty) return;

    final duration = _banners[_currentIndex].duration;
    _autoPlayTimer = Timer(Duration(seconds: duration), () {
      if (mounted && _banners.isNotEmpty) {
        _carouselController.animateToPage(
          (_currentIndex + 1) % _banners.length,
        );
      }
    });
  }

  List<BannerItem> _parseApiBanners(Map<String, dynamic> result) {
    if (result['success'] != true || result['data'] == null) return [];

    final data = result['data'];
    List<dynamic> rawList = [];

    if (data is Map && data['data'] is List) {
      rawList = data['data'] as List;
    } else if (data is List) {
      rawList = data;
    } else if (data is Map && data['banners'] is List) {
      rawList = data['banners'] as List;
    }

    final now = DateTime.now();
    final banners = <BannerItem>[];

    for (final item in rawList) {
      if (item is! Map) continue;

      // Check active
      if (item['active'] == false) continue;

      // Check dates
      try {
        if (item['starts_at'] != null) {
          final starts = DateTime.parse(item['starts_at']);
          if (now.isBefore(starts)) continue;
        }
        if (item['ends_at'] != null) {
          final ends = DateTime.parse(item['ends_at']);
          if (now.isAfter(ends)) continue;
        }
      } catch (_) {}

      final imageUrl = item['image_url'] ?? item['image'] ?? item['url'];
      if (imageUrl == null || imageUrl.toString().isEmpty) continue;

      final parsedStoreId = int.tryParse(
        (item['store_id'] ?? item['storeId'] ?? item['business_owner_id'])
                ?.toString() ??
            '',
      );

      banners.add(
        BannerItem(
          id: item['id'],
          storeId: parsedStoreId,
          imageUrl: imageUrl.toString(),
          // Store-linked banners stay longer so users can notice/click them.
          duration: parsedStoreId != null
              ? _storeBannerSeconds
              : _defaultBannerSeconds,
          displayOrder: item['display_order'] ?? 0,
        ),
      );
    }

    banners.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    return banners;
  }

  bool _sameBannerSet(List<BannerItem> next) {
    if (_banners.length != next.length) return false;
    for (var i = 0; i < _banners.length; i++) {
      final current = _banners[i];
      final incoming = next[i];
      if (current.id != incoming.id ||
          current.storeId != incoming.storeId ||
          current.imageUrl != incoming.imageUrl ||
          current.duration != incoming.duration ||
          current.displayOrder != incoming.displayOrder) {
        return false;
      }
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.locale.languageCode;
    final bannersAsync = ref.watch(promotionalBannersProvider(lang));

    return bannersAsync.when(
      // ✅ Hidden while loading - no spinner, no placeholder, nothing
      loading: () => const SizedBox.shrink(),

      // ✅ Hidden on error - fail silently
      error: (_, __) => const SizedBox.shrink(),

      // ✅ Show only when data arrives
      data: (result) {
        final banners = _parseApiBanners(result);

        // No banners from API → show nothing
        if (banners.isEmpty) return const SizedBox.shrink();

        // First time data arrives → set banners and start timer
        if (_banners.isEmpty || !_sameBannerSet(banners)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              setState(() {
                _banners = banners;
                _currentIndex = 0;
              });
              _startAutoPlay();
            }
          });
          return const SizedBox.shrink();
        }

        return Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: CarouselSlider.builder(
                  carouselController: _carouselController,
                  itemCount: _banners.length,
                  options: CarouselOptions(
                    height: 180,
                    viewportFraction: 1.0,
                    autoPlay: false, // Controlled by custom timer
                    enableInfiniteScroll: true,
                    onPageChanged: (index, _) {
                      if (mounted) {
                        setState(() => _currentIndex = index);
                        _startAutoPlay();
                      }
                    },
                  ),
                  itemBuilder: (context, index, _) {
                    final banner = _banners[index];
                    return GestureDetector(
                      onTap: banner.storeId == null
                          ? null
                          : () => openStoreProfileById(
                              context: context,
                              ref: ref,
                              storeId: banner.storeId!,
                            ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CustomNetworkImage(
                          imageUrl: banner.imageUrl,
                          fit: BoxFit.cover,
                          width: MediaQuery.of(context).size.width,
                          height: 180,
                          placeholder: 'default',
                        ),
                      ),
                    );
                  },
                ),
              ),

              const SizedBox(height: 12),

              // Dots indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: _banners.asMap().entries.map((entry) {
                  final isActive = _currentIndex == entry.key;
                  return GestureDetector(
                    onTap: () => _carouselController.animateToPage(entry.key),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: isActive ? 24.0 : 8.0,
                      height: 8.0,
                      margin: const EdgeInsets.symmetric(horizontal: 4.0),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: isActive
                            ? secondaryRed
                            : greyText.withOpacity(0.3),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        );
      },
    );
  }
}
