import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_text_styles.dart';

/// Uniqque Market hub: equal 3-column category tiles (no section title).
/// Global search lives next to share on the store header.
class UniqqueMarketHub extends StatelessWidget {
  const UniqqueMarketHub({
    super.key,
    required this.hubs,
    required this.onCategoryTap,
    this.onComingSoonTap,
    this.comingSoonLabel = 'Coming soon',
  });

  /// Each map: `name` (required), `image` (optional), `coming_soon` (optional).
  final List<Map<String, dynamic>> hubs;
  final ValueChanged<String> onCategoryTap;
  final ValueChanged<String>? onComingSoonTap;
  final String comingSoonLabel;

  static const _labelHeight = 34.0;

  @override
  Widget build(BuildContext context) {
    if (hubs.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: hubs.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 10,
          // Square image + fixed label band → uniform cells.
          childAspectRatio: 0.78,
        ),
        itemBuilder: (context, index) {
          final hub = hubs[index];
          final name = (hub['name']?.toString() ?? '').trim();
          final imageUrl = (hub['image']?.toString() ?? '').trim();
          final comingSoon = hub['coming_soon'] == true;
          return InkWell(
            onTap: () => comingSoon
                ? onComingSoonTap?.call(name)
                : onCategoryTap(name),
            borderRadius: BorderRadius.circular(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Opacity(
                          opacity: comingSoon ? 0.45 : 1,
                          child: ColoredBox(
                            color: AppColors.canvas,
                            child: imageUrl.isEmpty
                                ? const Center(
                                    child: Icon(
                                      Icons.storefront_outlined,
                                      color: AppColors.muted,
                                      size: 32,
                                    ),
                                  )
                                : CustomNetworkImage(
                                    imageUrl: imageUrl,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                    placeholder: 'restaurant',
                                  ),
                          ),
                        ),
                        if (comingSoon)
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              color: AppColors.ink.withValues(alpha: 0.72),
                              child: Text(
                                comingSoonLabel,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.cairo(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: _labelHeight,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: comingSoon ? AppColors.muted : AppColors.ink,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
