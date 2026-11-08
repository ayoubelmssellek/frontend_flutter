import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/repositories/order_repository.dart';
import 'package:food_app/services/home_bff_coordinator.dart';
import 'package:food_app/services/order_chat_local_store.dart';

/// Repository Providers
final orderRepositoryProvider = Provider((ref) => OrderRepository());

/// Create Order Provider
final createOrderProvider =
    FutureProvider.family<Map<String, dynamic>, Map<String, dynamic>>((
      ref,
      orderData,
    ) async {
      final orderRepo = ref.read(orderRepositoryProvider);
      return await orderRepo.createOrder(orderData);
    });

/// Client ID Provider - Uses both currentUserProvider and clientHomeStateProvider
final clientIdProvider = Provider<int>((ref) {
  final clientHomeState = ref.watch(clientHomeStateProvider);

  // Prefer home-state / BFF me first (avoids forcing GET /me via currentUserProvider).
  if (clientHomeState.isLoggedIn && clientHomeState.userData != null) {
    final userDataMap =
        clientHomeState.userData!['data'] as Map<String, dynamic>?;
    final clientId = userDataMap?['client_id'];
    if (clientId is int && clientId != 0) {
      return clientId;
    }
    final asInt = int.tryParse('${userDataMap?['client_id'] ?? ''}');
    if (asInt != null && asInt != 0) return asInt;
  }

  // During /home prime, do not watch currentUserProvider (that triggers GET /me).
  if (HomeBffCoordinator.deferSideFetches) {
    return 0;
  }

  final currentUserAsync = ref.watch(currentUserProvider);

  if (currentUserAsync.hasValue && currentUserAsync.value != null) {
    final userData = currentUserAsync.value!;

    if (userData['success'] == true && userData['data'] != null) {
      final userDataMap = userData['data'] as Map<String, dynamic>;
      final clientId = userDataMap['client_id'];

      if (clientId != null && clientId is int && clientId != 0) {
        return clientId;
      }
    }
  }

  if (currentUserAsync.hasValue && currentUserAsync.value != null) {
    final userData = currentUserAsync.value!;
    if (userData['success'] == true && userData['data'] != null) {
      final userDataMap = userData['data'] as Map<String, dynamic>;
      final userId = userDataMap['id'];
      if (userId != null && userId is int) {
        return userId;
      }
    }
  }

  return 0;
});

/// Client Orders Provider — page size 10, loadMore on scroll.
final clientOrdersProvider =
    StateNotifierProvider<ClientOrdersNotifier, AsyncValue<ClientOrdersListState>>((
      ref,
    ) {
      // No auto-load on home — ClientOrdersPage loads when opened.
      return ClientOrdersNotifier(ref);
    });

final activeClientOrdersProvider = StateNotifierProvider<ActiveClientOrdersNotifier,
    AsyncValue<List<ClientOrder>>>((ref) {
  final notifier = ActiveClientOrdersNotifier(ref);
  return notifier;
});

class ClientOrdersListState {
  const ClientOrdersListState({
    this.orders = const [],
    this.hasMore = false,
    this.isLoadingMore = false,
    this.page = 0,
  });

  final List<ClientOrder> orders;
  final bool hasMore;
  final bool isLoadingMore;
  final int page;

  ClientOrdersListState copyWith({
    List<ClientOrder>? orders,
    bool? hasMore,
    bool? isLoadingMore,
    int? page,
  }) {
    return ClientOrdersListState(
      orders: orders ?? this.orders,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      page: page ?? this.page,
    );
  }
}

class ClientOrdersNotifier
    extends StateNotifier<AsyncValue<ClientOrdersListState>> {
  final Ref ref;
  final _store = OrderChatLocalStore.instance;
  Future<void>? _hydrateFuture;

  ClientOrdersNotifier(this.ref) : super(_initialState()) {
    unawaited(ensureHydrated());
  }

  static AsyncValue<ClientOrdersListState> _initialState() {
    final peeked = OrderChatLocalStore.instance.peekClientOrders();
    if (peeked != null && peeked.isNotEmpty) {
      return AsyncValue.data(ClientOrdersListState(orders: peeked));
    }
    // Same as request chats: empty data, never AsyncLoading flash.
    return const AsyncValue.data(ClientOrdersListState());
  }

  /// Disk → memory before first Chats paint.
  Future<void> ensureHydrated() {
    return _hydrateFuture ??= _hydrateFromCache();
  }

  Future<void> _hydrateFromCache() async {
    final cached = await _store.loadClientOrders();
    if (cached.isEmpty) return;
    final current = state.valueOrNull;
    if (current != null && current.orders.isNotEmpty) return;
    state = AsyncValue.data(ClientOrdersListState(orders: cached));
  }

  Future<void> _persist(ClientOrdersListState listState) async {
    await _store.saveClientOrders(listState.orders);
  }

  Future<void> loadClientOrders(
    int clientId, {
    String caller = 'unknown',
  }) async {
    final isLoggedIn = ref.read(authStateProvider);
    if (!isLoggedIn) {
      state = const AsyncValue.data(ClientOrdersListState());
      return;
    }

    // Never AsyncLoading — keep cached/empty list visible (WhatsApp-style).
    try {
      final orderRepo = ref.read(orderRepositoryProvider);
      final page = await orderRepo.getClientOrdersPage(
        page: 1,
        caller: 'ClientOrdersNotifier.load:$caller',
      );
      final next = ClientOrdersListState(
        orders: page.orders,
        hasMore: page.hasMore,
        page: 1,
      );
      state = AsyncValue.data(next);
      await _persist(next);
    } catch (e) {
      // Keep whatever is already on screen.
      if (state.valueOrNull == null) {
        state = const AsyncValue.data(ClientOrdersListState());
      }
    }
  }

  Future<void> refreshClientOrders(
    int clientId, {
    String caller = 'unknown',
  }) async {
    final isLoggedIn = ref.read(authStateProvider);
    if (!isLoggedIn) {
      return;
    }

    try {
      final orderRepo = ref.read(orderRepositoryProvider);
      final page = await orderRepo.getClientOrdersPage(
        page: 1,
        caller: 'ClientOrdersNotifier.refresh:$caller',
      );
      final next = ClientOrdersListState(
        orders: page.orders,
        hasMore: page.hasMore,
        page: 1,
      );
      state = AsyncValue.data(next);
      await _persist(next);
    } catch (e) {
      // Keep existing state on error
    }
  }

  /// Apply first page of orders from GET /home without a second network call.
  Future<void> applyFromHome(
    List<ClientOrder> orders, {
    bool hasMore = false,
  }) async {
    final next = ClientOrdersListState(
      orders: orders,
      hasMore: hasMore,
      page: 1,
    );
    state = AsyncValue.data(next);
    await _persist(next);
  }

  Future<void> loadMore(int clientId) async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.isLoadingMore) return;
    if (clientId == 0) return;

    state = AsyncData(current.copyWith(isLoadingMore: true));

    final nextPage = current.page + 1;
    final result = await ref.read(orderRepositoryProvider).getClientOrdersPage(
          page: nextPage,
          caller: 'ClientOrdersNotifier.loadMore',
        );

    final existingIds = current.orders.map((e) => e.id).toSet();
    final appended = [
      ...current.orders,
      ...result.orders.where((o) => !existingIds.contains(o.id)),
    ];

    final next = current.copyWith(
      orders: appended,
      hasMore: result.hasMore,
      isLoadingMore: false,
      page: nextPage,
    );
    state = AsyncData(next);
    await _persist(next);
  }

  void upsertOrder(ClientOrder order) {
    if (order.isEmpty) return;

    final current = state.valueOrNull ?? const ClientOrdersListState();
    final next = List<ClientOrder>.from(current.orders);
    final index = next.indexWhere((o) => o.id == order.id);

    if (index >= 0) {
      next[index] = order;
    } else {
      next.insert(0, order);
    }

    next.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final listState = current.copyWith(orders: next);
    state = AsyncValue.data(listState);
    _persist(listState);
  }

  void clearOrders() {
    state = const AsyncValue.data(ClientOrdersListState());
    _persist(const ClientOrdersListState());
  }
}

class ActiveClientOrdersNotifier
    extends StateNotifier<AsyncValue<List<ClientOrder>>> {
  final Ref ref;

  ActiveClientOrdersNotifier(this.ref) : super(const AsyncValue.data([]));

  Future<void> loadActiveClientOrders(
    int clientId, {
    String caller = 'unknown',
  }) async {
    final isLoggedIn = ref.read(authStateProvider);
    if (!isLoggedIn) {
      state = const AsyncValue.data([]);
      return;
    }

    // Keep visible orders when reloading to avoid home-section flicker.
    final hasExistingOrders = (state.valueOrNull?.isNotEmpty ?? false);
    if (!hasExistingOrders) {
      state = const AsyncValue.loading();
    }
    try {
      final orderRepo = ref.read(orderRepositoryProvider);
      final orders = await orderRepo.getActiveClientOrders(
        clientId,
        caller: 'ActiveClientOrdersNotifier.load:$caller',
      );
      state = AsyncValue.data(orders);
    } catch (e) {
      state = const AsyncValue.data([]);
    }
  }

  Future<void> refreshActiveClientOrders(
    int clientId, {
    String caller = 'unknown',
  }) async {
    final isLoggedIn = ref.read(authStateProvider);
    if (!isLoggedIn) {
      state = const AsyncValue.data([]);
      return;
    }

    try {
      final orderRepo = ref.read(orderRepositoryProvider);
      final orders = await orderRepo.getActiveClientOrders(
        clientId,
        caller: 'ActiveClientOrdersNotifier.refresh:$caller',
      );
      state = AsyncValue.data(orders);
    } catch (e) {
      state = const AsyncValue.data([]);
    }
  }

  /// Apply orders from GET /home without a second network call.
  void applyFromHome(List<ClientOrder> orders) {
    state = AsyncValue.data(orders);
  }

  void upsertOrder(ClientOrder order) {
    if (order.isEmpty) return;

    final isActive =
        order.status == OrderStatus.pending || order.status == OrderStatus.accepted;
    final current = state.valueOrNull ?? const <ClientOrder>[];
    final next = List<ClientOrder>.from(current);
    final index = next.indexWhere((o) => o.id == order.id);

    if (isActive) {
      if (index >= 0) {
        next[index] = order;
      } else {
        next.insert(0, order);
      }
      next.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      state = AsyncValue.data(next);
      return;
    }

    if (index >= 0) {
      next.removeAt(index);
      state = AsyncValue.data(next);
    }
  }

  void clearOrders() {
    state = const AsyncValue.data([]);
  }
}

// Other order-related providers...
final orderDetailsProvider = FutureProvider.family<ClientOrder, int>((
  ref,
  orderId,
) async {
  final orderRepo = ref.read(orderRepositoryProvider);
  return await orderRepo.getOrderDetails(orderId);
});

final userOrdersProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final orderRepo = ref.read(orderRepositoryProvider);
  return await orderRepo.getClientOrdersLegacy();
});

final orderDetailsByIdProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, orderId) async {
      final orderRepo = ref.read(orderRepositoryProvider);
      return await orderRepo.getOrderDetailsById(orderId);
    });

ClientOrder? extractClientOrderFromCreateResponse(dynamic payload) {
  if (payload is! Map) return null;

  final root = Map<String, dynamic>.from(payload as Map);
  final dynamic dataNode = root['data'];
  final Map<String, dynamic>? dataMap = dataNode is Map
      ? Map<String, dynamic>.from(dataNode)
      : null;

  final candidates = <Map<String, dynamic>>[
    if (root['order'] is Map) Map<String, dynamic>.from(root['order'] as Map),
    if (dataMap != null && dataMap['order'] is Map)
      Map<String, dynamic>.from(dataMap['order'] as Map),
    if (dataMap != null) dataMap,
    root,
  ];

  for (final candidate in candidates) {
    try {
      final parsed = ClientOrder.fromJson(candidate);
      if (!parsed.isEmpty) {
        return parsed;
      }
    } catch (_) {
      // Skip malformed shapes and continue trying fallback nodes.
    }
  }

  return null;
}
