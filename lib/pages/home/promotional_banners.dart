// lib/widgets/home_page/promotional_banners.dart
import 'package:flutter/material.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';

// Color Palette
const Color primaryYellow = Color(0xFFCFC000);
const Color secondaryRed = Color(0xFFC63232);
const Color accentYellow = Color(0xFFFFD600);
const Color black = Color(0xFF000000);
const Color white = Color(0xFFFFFFFF);
const Color greyBg = Color(0xFFF8F8F8);
const Color greyText = Color(0xFF666666);
const Color lightGrey = Color(0xFFF0F0F0);

class PromotionalBannersSection extends StatefulWidget {
  const PromotionalBannersSection({super.key});

  @override
  State<PromotionalBannersSection> createState() => _PromotionalBannersSectionState();
}

class _PromotionalBannersSectionState extends State<PromotionalBannersSection> {
  int _currentIndex = 0;
  final CarouselSliderController _carouselController = CarouselSliderController();
  List<String> _validBanners = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    // Only initialize non-context dependent state here
    _validBanners = [];
    _isLoading = true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Load banners here since we need context.locale
    _loadValidBanners();
  }

  // ✅ Check which images exist and only show valid ones
  Future<void> _loadValidBanners() async {
    final List<String> bannerImages = _getBannersForLanguage();
    final List<String> validBanners = [];

    for (String imagePath in bannerImages) {
      try {
        await rootBundle.load(imagePath);
        validBanners.add(imagePath);
      } catch (e) {
        // Silently skip missing images
        print('Skipping missing banner: $imagePath');
      }
    }

    if (mounted) {
      setState(() {
        _validBanners = validBanners;
        _isLoading = false;
      });
    }
  }

  List<String> _getBannersForLanguage() {
    final String languageCode = context.locale.languageCode;
    
    // Define banners for each language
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
    // ✅ If loading or no valid banners, hide section completely
    if (_isLoading || _validBanners.isEmpty) {
      return const SizedBox.shrink();
    }
    
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: CarouselSlider(
              carouselController: _carouselController,
              options: CarouselOptions(
                height: 180,
                viewportFraction: 1.0,
                enlargeCenterPage: false,
                autoPlay: true,
                autoPlayInterval: const Duration(seconds: 4),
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
              items: _validBanners.map((imagePath) {
                return Builder(
                  builder: (BuildContext context) {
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
                        child: Image.asset(
                          imagePath,
                          fit: BoxFit.cover,
                        ),
                      ),
                    );
                  },
                );
              }).toList(),
            ),
          ),
          
          const SizedBox(height: 12),
          
          // Dots Indicator
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: _validBanners.asMap().entries.map((entry) {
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