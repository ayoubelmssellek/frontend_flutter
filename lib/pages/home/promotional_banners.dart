// lib/widgets/home_page/promotional_banners.dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:food_app/providers/promotional_banners_provider/promotional_banners_providers.dart';
import 'package:food_app/core/image_helper.dart';

// Color Palette
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class BannerItem {
  final String imageUrl;
  final bool isLocal;
  final int duration; // Duration in seconds

  BannerItem({
    required this.imageUrl,
    required this.isLocal,
    required this.duration,
  });
}

class PromotionalBannersSection extends ConsumerStatefulWidget {
  const PromotionalBannersSection({super.key});

  @override
  ConsumerState<PromotionalBannersSection> createState() => _PromotionalBannersSectionState();
}

class _PromotionalBannersSectionState extends ConsumerState<PromotionalBannersSection> {
  int _currentIndex = 0;
  final CarouselSliderController _carouselController = CarouselSliderController();
  List<BannerItem> _allBanners = [];
  bool _isLoadingLocal = true;
  bool _hasLoadedApiBanners = false;

  @override
  void initState() {
    super.initState();
    _allBanners = [];
    _isLoadingLocal = true;
    _hasLoadedApiBanners = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Load local banners first
    if (_isLoadingLocal) {
      _loadLocalBanners();
    }
  }

  /// Load local banners (quick, no waiting)
  Future<void> _loadLocalBanners() async {
    final List<String> localBannerPaths = _getLocalBannersForLanguage();
    final List<BannerItem> validLocalBanners = [];

    for (String imagePath in localBannerPaths) {
      try {
        await rootBundle.load(imagePath);
        validLocalBanners.add(BannerItem(
          imageUrl: imagePath,
          isLocal: true,
          duration: 4, // 4 seconds for local banners
        ));
      } catch (e) {
        // Silently skip missing images
      }
    }

    if (mounted) {
      setState(() {
        _allBanners = validLocalBanners;
        _isLoadingLocal = false;
      });
      
      // Now load API banners in background
      _loadApiBanners();
    }
  }

  /// Load API banners (in background, add when ready)
  Future<void> _loadApiBanners() async {
    if (_hasLoadedApiBanners) return;

    // Get current language
    final languageCode = context.locale.languageCode;
    
    // Fetch banners for current language
    final bannersAsync = ref.read(promotionalBannersProvider(languageCode));
    
    bannersAsync.when(
      data: (result) {
        if (result['success'] == true && result['data'] != null) {
          final data = result['data'];
          
          // Handle both array and object responses
          List<dynamic> bannersList = [];
          if (data is List) {
            bannersList = data;
          } else if (data is Map && data['banners'] != null) {
            bannersList = data['banners'] as List;
          }
          
          if (bannersList.isNotEmpty && mounted && !_hasLoadedApiBanners) {
            final List<BannerItem> apiBanners = [];
            
            for (var banner in bannersList) {
              if (banner is Map) {
                final imageUrl = banner['image_url'] ?? banner['image'] ?? banner['url'];
                if (imageUrl != null && imageUrl.toString().isNotEmpty) {
                  apiBanners.add(BannerItem(
                    imageUrl: imageUrl.toString(),
                    isLocal: false,
                    duration: 6, // 6 seconds for API banners (longer)
                  ));
                }
              }
            }
            
            if (apiBanners.isNotEmpty) {
              setState(() {
                // Add API banners after local banners
                _allBanners = [..._allBanners, ...apiBanners];
                _hasLoadedApiBanners = true;
              });
            }
          }
        }
      },
      loading: () {
        // Do nothing, local banners are already showing
      },
      error: (error, stack) {
        // Silently fail, local banners are still showing
      },
    );
  }

  List<String> _getLocalBannersForLanguage() {
    final String languageCode = context.locale.languageCode;
    
    // Define local banners for each language
    final Map<String, List<String>> languageBanners = {
      'ar': [
        'assets/images/ar1.png',
        'assets/images/ar2.png',
        'assets/images/ar3.png',
      ],
      'en': [
        'assets/images/en1.png',
        'assets/images/en2.png',
        'assets/images/en3.png',
      ],
      'fr': [
        'assets/images/fr1.png',
        'assets/images/fr2.png',
        'assets/images/fr3.png',
      ],
    };

    // Return banners for current language or default to Arabic
    return languageBanners[languageCode] ?? languageBanners['ar']!;
  }

  @override
  Widget build(BuildContext context) {
    // Show local banners immediately, no loading state
    if (_allBanners.isEmpty) {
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
              itemCount: _allBanners.length,
              options: CarouselOptions(
                height: 180,
                viewportFraction: 1.0,
                enlargeCenterPage: false,
                autoPlay: true,
                autoPlayInterval: Duration(
                  seconds: _allBanners[_currentIndex].duration,
                ),
                autoPlayAnimationDuration: const Duration(milliseconds: 800),
                autoPlayCurve: Curves.fastOutSlowIn,
                onPageChanged: (index, reason) {
                  if (mounted) {
                    setState(() {
                      _currentIndex = index;
                    });
                  }
                },
              ),
              itemBuilder: (BuildContext context, int index, int realIndex) {
                final banner = _allBanners[index];
                
                return Container(
                  width: MediaQuery.of(context).size.width,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: black.withOpacity(0.1),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: banner.isLocal
                        ? Image.asset(
                            banner.imageUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: lightGrey,
                                child: const Center(
                                  child: Icon(Icons.image_not_supported, color: greyText),
                                ),
                              );
                            },
                          )
                        : CustomNetworkImage(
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
          
          // Dots Indicator
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: _allBanners.asMap().entries.map((entry) {
              return GestureDetector(
                onTap: () => _carouselController.animateToPage(entry.key),
                child: Container(
                  width: _currentIndex == entry.key ? 24.0 : 8.0,
                  height: 8.0,
                  margin: const EdgeInsets.symmetric(horizontal: 4.0),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    color: _currentIndex == entry.key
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
  }
}