import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/repositories/favorites_repository.dart';
import 'package:food_app/services/favorites_local_store.dart';

final favoritesRepositoryProvider = Provider((ref) => FavoritesRepository());

final favoritesProvider =
    StateNotifierProvider<FavoritesNotifier, List<FavoriteItem>>((ref) {
  return FavoritesNotifier(ref);
});

class FavoritesNotifier extends StateNotifier<List<FavoriteItem>> {
  FavoritesNotifier(this.ref)
      : super(FavoritesLocalStore.instance.peek() ?? const []) {
    unawaited(ensureHydrated());
    ref.listen<bool>(authStateProvider, (previous, next) {
      if (next == true) {
        unawaited(refresh());
      } else if (previous == true && next == false) {
        state = const [];
        unawaited(_store.save(const []));
      }
    });
  }

  final Ref ref;
  final _store = FavoritesLocalStore.instance;
  Future<void>? _hydrateFuture;

  Future<void> ensureHydrated() {
    return _hydrateFuture ??= _hydrate();
  }

  Future<void> _hydrate() async {
    final cached = await _store.load();
    if (cached.isNotEmpty && state.isEmpty) {
      state = cached;
    }
    if (ref.read(authStateProvider)) {
      await refresh();
    }
  }

  bool isStoreFavorite(int storeId) =>
      state.any((e) => e.isStore && e.favoritableId == storeId);

  bool isProductFavorite(int productId) =>
      state.any((e) => e.isProduct && e.favoritableId == productId);

  Future<void> refresh() async {
    final loggedIn = ref.read(authStateProvider);
    if (!loggedIn) {
      state = const [];
      await _store.save(const []);
      return;
    }
    final result = await ref.read(favoritesRepositoryProvider).list();
    if (result['success'] == true && result['items'] is List<FavoriteItem>) {
      final items = List<FavoriteItem>.from(result['items'] as List<FavoriteItem>);
      state = items;
      await _store.save(items);
    }
  }

  Future<bool> toggleStore({
    required int storeId,
    String? title,
    String? subtitle,
    String? image,
  }) {
    return _toggle(
      type: 'store',
      id: storeId,
      businessOwnerId: storeId,
      title: title,
      subtitle: subtitle,
      image: image,
    );
  }

  Future<bool> toggleProduct({
    required int productId,
    required int storeId,
    String? title,
    String? subtitle,
    String? image,
  }) {
    return _toggle(
      type: 'product',
      id: productId,
      businessOwnerId: storeId,
      title: title,
      subtitle: subtitle,
      image: image,
    );
  }

  Future<bool> _toggle({
    required String type,
    required int id,
    int? businessOwnerId,
    String? title,
    String? subtitle,
    String? image,
  }) async {
    final loggedIn = ref.read(authStateProvider);
    if (!loggedIn) return false;

    final currently = state.any(
      (e) => e.type == type && e.favoritableId == id,
    );

    // Optimistic update.
    if (currently) {
      state = state
          .where((e) => !(e.type == type && e.favoritableId == id))
          .toList();
    } else {
      state = [
        FavoriteItem(
          type: type,
          favoritableId: id,
          businessOwnerId: businessOwnerId,
          title: title,
          subtitle: subtitle,
          image: image,
        ),
        ...state,
      ];
    }
    await _store.save(state);

    final result = await ref.read(favoritesRepositoryProvider).toggle(
          type: type,
          id: id,
          businessOwnerId: businessOwnerId,
          title: title,
          subtitle: subtitle,
          image: image,
        );

    if (result['success'] != true) {
      // Revert optimistic change.
      await refresh();
      return currently;
    }

    final favorited = result['favorited'] == true;
    if (favorited && result['item'] is FavoriteItem) {
      final item = result['item'] as FavoriteItem;
      state = [
        item,
        ...state.where((e) => e.key != item.key),
      ];
      await _store.save(state);
    } else if (!favorited) {
      state = state
          .where((e) => !(e.type == type && e.favoritableId == id))
          .toList();
      await _store.save(state);
    }
    return favorited;
  }
}
