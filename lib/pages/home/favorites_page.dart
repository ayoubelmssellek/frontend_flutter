import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/image_helper.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/favorites_provider.dart';
import 'package:food_app/services/favorites_local_store.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/utils/store_navigation_helper.dart';

String _favTr(String key, String fallback) {
  try {
    final t = key.tr();
    return t == key ? fallback : t;
  } catch (_) {
    return fallback;
  }
}

class FavoritesPage extends ConsumerStatefulWidget {
  const FavoritesPage({super.key});

  @override
  ConsumerState<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends ConsumerState<FavoritesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await ref.read(favoritesProvider.notifier).ensureHydrated();
    await ref.read(favoritesProvider.notifier).refresh();
    if (mounted) setState(() => _refreshing = false);
  }

  @override
  Widget build(BuildContext context) {
    final loggedIn = ref.watch(authStateProvider);
    final items = ref.watch(favoritesProvider);
    final stores = items.where((e) => e.isStore).toList();
    final products = items.where((e) => e.isProduct).toList();

    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        backgroundColor: AppColors.appBar,
        foregroundColor: AppColors.onAppBar,
        title: Text(_favTr('favorites.title', 'Favorites')),
        bottom: TabBar(
          controller: _tabs,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.muted,
          indicatorColor: AppColors.primary,
          tabs: [
            Tab(text: _favTr('favorites.stores', 'Stores')),
            Tab(text: _favTr('favorites.products', 'Products')),
          ],
        ),
      ),
      body: !loggedIn
          ? _empty(
              _favTr('favorites.sign_in', 'Sign in to save favorites'),
            )
          : Column(
              children: [
                if (_refreshing) const LinearProgressIndicator(minHeight: 2),
                Expanded(
                  child: TabBarView(
                    controller: _tabs,
                    children: [
                      _list(
                        stores,
                        empty: _favTr(
                          'favorites.no_stores',
                          'No favorite stores yet',
                        ),
                      ),
                      _list(
                        products,
                        empty: _favTr(
                          'favorites.no_products',
                          'No favorite products yet',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _empty(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.favorite_border_rounded,
              size: 56,
              color: AppColors.muted.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list(List<FavoriteItem> items, {required String empty}) {
    if (items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          children: [
            SizedBox(height: MediaQuery.of(context).size.height * 0.2),
            _empty(empty),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final item = items[index];
          return _FavoriteTile(
            item: item,
            onOpen: () => _open(item),
            onRemove: () async {
              final n = ref.read(favoritesProvider.notifier);
              if (item.isStore) {
                await n.toggleStore(storeId: item.favoritableId);
              } else {
                await n.toggleProduct(
                  productId: item.favoritableId,
                  storeId: item.businessOwnerId ?? 0,
                );
              }
            },
          );
        },
      ),
    );
  }

  Future<void> _open(FavoriteItem item) async {
    final storeId = item.isStore
        ? item.favoritableId
        : (item.businessOwnerId ?? 0);
    if (storeId <= 0) return;
    await openStoreProfileById(
      context: context,
      ref: ref,
      storeId: storeId,
      initialProductId: item.isProduct ? '${item.favoritableId}' : null,
    );
  }
}

class _FavoriteTile extends StatelessWidget {
  const _FavoriteTile({
    required this.item,
    required this.onOpen,
    required this.onRemove,
  });

  final FavoriteItem item;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: (item.image != null && item.image!.isNotEmpty)
                      ? CustomNetworkImage(
                          imageUrl: item.image!,
                          width: 64,
                          height: 64,
                          fit: BoxFit.cover,
                          placeholder: 'default',
                        )
                      : ColoredBox(
                          color: AppColors.surfaceStrong,
                          child: Icon(
                            item.isStore
                                ? Icons.storefront_rounded
                                : Icons.shopping_bag_outlined,
                            color: AppColors.muted,
                          ),
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title?.trim().isNotEmpty == true
                          ? item.title!
                          : (item.isStore
                              ? _favTr('favorites.store', 'Store')
                              : _favTr('favorites.product', 'Product')),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColors.ink,
                      ),
                    ),
                    if (item.subtitle?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(
                        item.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                onPressed: onRemove,
                icon: const Icon(
                  Icons.favorite_rounded,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
