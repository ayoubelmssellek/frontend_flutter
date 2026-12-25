import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/providers/market_quick_access_provider.dart';
import 'package:food_app/repositories/market_quick_access_repository.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/store_navigation_helper.dart';
import 'package:food_app/widgets/home_page/api_section_width_reveal.dart';

String _qaTr(String key, String fallback) {
  try {
    final t = 'home_page.$key'.tr();
    return t == 'home_page.$key' ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

/// Home quick-access row: up to 4 categories from any store, set on the dashboard.
class MarketQuickAccessSection extends ConsumerWidget {
  const MarketQuickAccessSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(marketQuickAccessProvider);

    return async.when(
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
      data: (items) {
        if (items.isEmpty) return const SizedBox.shrink();
        return ApiSectionWidthReveal(
          visible: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _qaTr('market_quick_access', 'Quick access'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: _QuickAccessTile(
                          item: items[i],
                          onTap: () => openMarketQuickAccessDepartment(
                            context: context,
                            ref: ref,
                            hubName: items[i].hubName,
                            storeId: items[i].storeId,
                            categoryImage: items[i].imageUrl,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _QuickAccessTile extends StatelessWidget {
  const _QuickAccessTile({
    required this.item,
    required this.onTap,
  });

  final MarketQuickAccessItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final image = (item.imageUrl ?? '').trim();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ColoredBox(
                  color: AppColors.canvas,
                  child: image.isEmpty
                      ? const Center(
                          child: Icon(
                            Icons.category_outlined,
                            color: AppColors.muted,
                            size: 28,
                          ),
                        )
                      : CustomNetworkImage(
                          imageUrl: image,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                          placeholder: 'restaurant',
                        ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                height: 1.15,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
