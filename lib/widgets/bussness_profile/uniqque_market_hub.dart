import 'package:flutter/material.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_text_styles.dart';

/// Uniqque Market hub: equal 3-column category tiles (no section title).
/// Global search lives next to share on the store header.
class UniqqueMarketHub extends StatelessWidget {
  const UniqqueMarketHub({
    super.key,
    required this.grouped,
    required this.onCategoryTap,
  });

  final Map<String, List<dynamic>> grouped;
  final ValueChanged<String> onCategoryTap;

  static const _labelHeight = 34.0;

  @override
  Widget build(BuildContext context) {
    final entries = grouped.entries.toList();
    if (entries.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: entries.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 10,
          // Square image + fixed label band → uniform cells.
          childAspectRatio: 0.78,
        ),
        itemBuilder: (context, index) {
          final entry = entries[index];
          final imageUrl = _firstImage(entry.value);
          return InkWell(
            onTap: () => onCategoryTap(entry.key),
            borderRadius: BorderRadius.circular(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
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
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: _labelHeight,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Text(
                      entry.key,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.cairo(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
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

  static String _firstImage(List<dynamic> products) {
    for (final p in products) {
      if (p is! Map) continue;
      final url = (p['product_image'] ?? p['image'])?.toString() ?? '';
      if (url.isNotEmpty) return url;
    }
    return '';
  }
}
