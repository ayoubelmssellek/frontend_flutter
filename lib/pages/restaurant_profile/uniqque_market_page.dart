import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/shop_model.dart';
import 'package:food_app/pages/restaurant_profile/uniqque_market_department_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/uniqque_market_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/bussness_profile/cart_bottom_bar.dart';
import 'package:food_app/widgets/bussness_profile/restaurant_header.dart';
import 'package:food_app/widgets/bussness_profile/restaurant_info.dart';
import 'package:food_app/widgets/bussness_profile/uniqque_market_hub.dart';
import 'package:share_plus/share_plus.dart';

String _umTr(String key, String fallback) {
  try {
    final full = 'market_catalog.$key';
    final t = full.tr();
    return t == full ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

/// Uniqque Market hub. Opens instantly when shop is prefetched.
class UniqqueMarketPage extends ConsumerStatefulWidget {
  const UniqqueMarketPage({
    super.key,
    this.shop,
    this.typeId,
    this.typeName,
  }) : assert(
          shop != null || (typeId != null && typeName != null),
          'Provide shop or typeId+typeName',
        );

  final Shop? shop;
  final int? typeId;
  final String? typeName;

  @override
  ConsumerState<UniqqueMarketPage> createState() => _UniqqueMarketPageState();
}

class _UniqqueMarketPageState extends ConsumerState<UniqqueMarketPage> {
  Future<void> _shareStore(Shop shop) async {
    final url = 'https://uniqque.online/open/${shop.id}';
    await Share.share('${shop.name}\n$url', subject: shop.name);
  }

  void _openDepartment(
    Shop shop,
    List<Map<String, dynamic>> products,
    String departmentName,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UniqqueMarketDepartmentPage(
          shop: shop,
          departmentName: departmentName,
          products: products,
        ),
      ),
    );
  }

  void _openGlobalSearch(Shop shop) {
    final result =
        ref.read(businessProductsProvider(shop.id.toString())).asData?.value;
    final raw = (result != null && result['data'] is List)
        ? result['data'] as List<dynamic>
        : const <dynamic>[];
    final products = _typedProducts(raw);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UniqqueMarketGlobalSearchPage(
          shop: shop,
          products: products,
        ),
      ),
    );
  }

  Shop? _resolvedShop() {
    if (widget.shop != null) return widget.shop;
    final typeId = widget.typeId;
    final typeName = widget.typeName;
    if (typeId == null || typeName == null) return null;
    final args = UniqqueMarketLookupArgs(typeId: typeId, typeName: typeName);
    return ref.watch(uniqqueMarketShopProvider(args)).asData?.value;
  }

  bool _isResolvingShop() {
    if (widget.shop != null) return false;
    final typeId = widget.typeId;
    final typeName = widget.typeName;
    if (typeId == null || typeName == null) return false;
    final args = UniqqueMarketLookupArgs(typeId: typeId, typeName: typeName);
    return ref.watch(uniqqueMarketShopProvider(args)).isLoading;
  }

  bool _shopFailed() {
    if (widget.shop != null) return false;
    final typeId = widget.typeId;
    final typeName = widget.typeName;
    if (typeId == null || typeName == null) return true;
    final args = UniqqueMarketLookupArgs(typeId: typeId, typeName: typeName);
    final async = ref.watch(uniqqueMarketShopProvider(args));
    return async.hasError || (async.hasValue && async.value == null);
  }

  @override
  Widget build(BuildContext context) {
    final shop = _resolvedShop();

    if (_shopFailed() && shop == null) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: AppColors.appBar,
          foregroundColor: AppColors.ink,
          title: const Text('Uniqque Market'),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _umTr('uniqque_market_missing', 'Uniqque Market not found'),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted),
            ),
          ),
        ),
      );
    }

    // Shop still resolving — full-page store skeleton (no spinner).
    if (shop == null || _isResolvingShop()) {
      return Scaffold(
        backgroundColor: AppColors.pageBg,
        body: CustomScrollView(
          physics: const NeverScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _UniqqueMarketSkeleton(
                topPad: MediaQuery.paddingOf(context).top,
                onBack: () => Navigator.of(context).maybePop(),
                includeHeader: true,
              ),
            ),
          ],
        ),
      );
    }

    final productsAsync =
        ref.watch(businessProductsProvider(shop.id.toString()));
    final offersAsync =
        ref.watch(businessActiveOffersProvider(shop.id.toString()));

    final offers = offersAsync.maybeWhen(
      data: (result) {
        if (result['success'] != true) return <Map<String, dynamic>>[];
        final raw = result['data'];
        if (raw is! List) return <Map<String, dynamic>>[];
        return raw
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      },
      orElse: () => <Map<String, dynamic>>[],
    );

    return Scaffold(
      backgroundColor: AppColors.pageBg,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                RestaurantHeader(
                  shop: shop,
                  showHeader: true,
                  onShare: () => _shareStore(shop),
                  onSearch: () => _openGlobalSearch(shop),
                ),
                RestaurantInfo(
                  shop: shop,
                  showHeader: true,
                  showLocation: false,
                  activeOffers: offers,
                ),
              ],
            ),
          ),
          productsAsync.when(
            loading: () => const SliverToBoxAdapter(
              child: _UniqqueMarketSkeleton(
                topPad: 0,
                includeHeader: false,
              ),
            ),
            error: (_, __) => SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    _umTr('failed_load_products', 'Failed to load products'),
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
              ),
            ),
            data: (result) {
              if (result['success'] != true) {
                return ContainedSliverText(
                  _umTr('failed_load_products', 'Failed to load products'),
                );
              }

              final raw = result['data'] as List<dynamic>? ?? const [];
              final products = _typedProducts(raw);
              final grouped = _groupByCategory(raw);

              if (grouped.isEmpty) {
                return ContainedSliverText(
                  _umTr('no_categories', 'No categories yet'),
                );
              }

              return SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 28),
                  child: UniqqueMarketHub(
                    grouped: grouped,
                    onCategoryTap: (cat) =>
                        _openDepartment(shop, products, cat),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      bottomNavigationBar: CartBottomBar(shop: shop.toJson()),
    );
  }

  Map<String, List<dynamic>> _groupByCategory(List<dynamic> products) {
    final order = <String>[];
    final seen = <String>{};
    final grouped = <String, List<dynamic>>{};

    for (final raw in products) {
      if (raw is! Map) continue;
      final map = Map<String, dynamic>.from(raw);
      final leaf = (map['category_name']?.toString() ?? '').trim();
      if (leaf.isEmpty) continue;
      if (leaf.toLowerCase() == 'extra' || leaf.toLowerCase().contains('extra')) {
        continue;
      }
      final parent = (map['parent_category_name']?.toString() ?? '').trim();
      final hubKey = parent.isNotEmpty ? parent : leaf;
      if (seen.add(hubKey)) order.add(hubKey);
      grouped.putIfAbsent(hubKey, () => <dynamic>[]).add(map);
    }

    return {
      for (final c in order)
        if ((grouped[c] ?? const []).isNotEmpty) c: grouped[c]!,
    };
  }

  List<Map<String, dynamic>> _typedProducts(List<dynamic> products) {
    return products
        .whereType<Map>()
        .map((m) => Map<String, dynamic>.from(m))
        .where((p) {
          final cat = (p['category_name']?.toString() ?? '').toLowerCase();
          return cat.isNotEmpty && cat != 'extra' && !cat.contains('extra');
        })
        .toList();
  }
}

class ContainedSliverText extends StatelessWidget {
  const ContainedSliverText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: Text(text, style: const TextStyle(color: AppColors.muted)),
        ),
      ),
    );
  }
}

class _UniqqueMarketSkeleton extends StatefulWidget {
  const _UniqqueMarketSkeleton({
    required this.topPad,
    this.onBack,
    this.includeHeader = true,
  });

  final double topPad;
  final VoidCallback? onBack;
  final bool includeHeader;

  @override
  State<_UniqqueMarketSkeleton> createState() => _UniqqueMarketSkeletonState();
}

class _UniqqueMarketSkeletonState extends State<_UniqqueMarketSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = 0.55 + (_pulse.value * 0.35);
        return Opacity(opacity: t, child: child);
      },
      child: ColoredBox(
        color: AppColors.pageBg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.includeHeader) _buildHeaderSkeleton(),
            _buildHubSkeleton(),
          ],
        ),
      ),
    );
  }

  /// Mirrors [RestaurantHeader] shape — cover + back + avatar row.
  Widget _buildHeaderSkeleton() {
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              height: widget.topPad + 220,
              width: double.infinity,
              color: AppColors.surfaceStrong,
            ),
            Positioned(
              top: widget.topPad + 8,
              left: 16,
              child: Material(
                color: AppColors.scrim.withOpacity(0.55),
                shape: const CircleBorder(),
                child: IconButton(
                  onPressed: widget.onBack,
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: AppColors.onDark,
                    size: 22,
                  ),
                ),
              ),
            ),
            Positioned(
              top: widget.topPad + 8,
              right: 16,
              child: Row(
                children: [
                  _circleAction(),
                  const SizedBox(width: 8),
                  _circleAction(),
                ],
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      color: AppColors.canvas,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.canvas, width: 4),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceStrong,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _bone(180, 22, radius: 6),
                          const SizedBox(height: 10),
                          _bone(110, 14, radius: 6),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        // Info strip under header (matches RestaurantInfo spacing).
        ColoredBox(
          color: AppColors.canvas,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _bone(220, 14, radius: 4),
                const SizedBox(height: 10),
                _bone(140, 12, radius: 4),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _circleAction() {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.scrim.withOpacity(0.55),
        shape: BoxShape.circle,
      ),
    );
  }

  /// Mirrors [UniqqueMarketHub]: 3-col equal tiles (no title).
  Widget _buildHubSkeleton() {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, widget.includeHeader ? 4 : 16, 16, 28),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: 6,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 10,
          childAspectRatio: 0.78,
        ),
        itemBuilder: (_, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surfaceStrong,
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 34,
              child: Align(
                alignment: Alignment.topCenter,
                child: _bone(56, 12, radius: 4),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bone(double width, double height, {double radius = 8}) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surfaceStrong,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
