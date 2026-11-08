import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/notification_item.dart';
import 'package:food_app/repositories/notifications_repository.dart';
import 'package:food_app/services/home_bff_coordinator.dart';
import 'package:food_app/services/notifications_local_store.dart';

final notificationsRepositoryProvider = Provider(
  (ref) => NotificationsRepository(),
);

class NotificationsListState {
  const NotificationsListState({
    this.items = const [],
    this.hasMore = false,
    this.isLoadingMore = false,
    this.unreadCount = 0,
    this.page = 0,
  });

  final List<NotificationItem> items;
  final bool hasMore;
  final bool isLoadingMore;
  final int unreadCount;
  final int page;

  NotificationsListState copyWith({
    List<NotificationItem>? items,
    bool? hasMore,
    bool? isLoadingMore,
    int? unreadCount,
    int? page,
  }) {
    return NotificationsListState(
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      unreadCount: unreadCount ?? this.unreadCount,
      page: page ?? this.page,
    );
  }
}

/// AsyncNotifier — hydrate from cache first, then silent network refresh.
class NotificationsNotifier extends AsyncNotifier<NotificationsListState> {
  final _store = NotificationsLocalStore.instance;

  NotificationsListState? _parseCached(Map<String, dynamic>? cached) {
    if (cached == null) return null;
    final rawItems = cached['items'];
    if (rawItems is! List) return null;
    final items = <NotificationItem>[];
    for (final e in rawItems) {
      if (e is! Map) continue;
      try {
        items.add(NotificationItem.fromJson(Map<String, dynamic>.from(e)));
      } catch (_) {}
    }
    return NotificationsListState(
      items: items,
      hasMore: cached['has_more'] == true,
      page: int.tryParse('${cached['page']}') ?? (items.isEmpty ? 0 : 1),
      unreadCount: int.tryParse('${cached['unread_count']}') ??
          items.where((i) => !i.isRead).length,
    );
  }

  Future<void> _persist(NotificationsListState list) async {
    await _store.save(
      items: list.items,
      hasMore: list.hasMore,
      unreadCount: list.unreadCount,
      page: list.page,
    );
  }

  Future<NotificationsListState> _fetchPage1() async {
    final result = await ref
        .read(notificationsRepositoryProvider)
        .fetchNotifications(page: 1);
    return NotificationsListState(
      items: result.items,
      hasMore: result.hasMore,
      page: 1,
      unreadCount: result.unreadCount ??
          result.items.where((i) => !i.isRead).length,
    );
  }

  @override
  Future<NotificationsListState> build() async {
    final cached = _parseCached(await _store.load());
    if (cached != null && cached.items.isNotEmpty) {
      // Don't race GET /client/notifications while /home is priming.
      if (!HomeBffCoordinator.deferSideFetches) {
        Future.microtask(() => refresh(silent: true));
      }
      return cached;
    }
    if (HomeBffCoordinator.deferSideFetches) {
      return const NotificationsListState();
    }
    final fresh = await _fetchPage1();
    await _persist(fresh);
    return fresh;
  }

  Future<void> markAsRead(String itemId) async {
    final current = state.valueOrNull;
    if (current == null) return;

    final wasUnread =
        current.items.any((item) => item.id == itemId && !item.isRead);

    final next = current.copyWith(
      items: current.items.map((item) {
        if (item.id == itemId) return item.copyWith(isRead: true);
        return item;
      }).toList(),
      unreadCount: wasUnread
          ? (current.unreadCount > 0 ? current.unreadCount - 1 : 0)
          : current.unreadCount,
    );
    state = AsyncData(next);
    await _persist(next);

    final id = int.tryParse(itemId);
    if (id != null) {
      await ref.read(notificationsRepositoryProvider).markAsRead(id);
    }
  }

  Future<void> refresh({bool silent = false}) async {
    final hasData = state.valueOrNull?.items.isNotEmpty ?? false;
    if (!silent && !hasData) {
      state = const AsyncLoading();
    }

    try {
      final next = await _fetchPage1();
      state = AsyncData(next);
      await _persist(next);
    } catch (_) {
      if (!hasData) {
        state = const AsyncData(NotificationsListState());
      }
    }
  }

  /// Apply page-1 notifications from GET /home without a second network call.
  Future<void> applyFromHome(NotificationsListState list) async {
    state = AsyncData(list);
    await _persist(list);
  }

  /// Badge only from GET /home — do not replace the list (loaded when page opens).
  Future<void> applyUnreadCountFromHome(int unreadCount) async {
    final current = state.valueOrNull ?? const NotificationsListState();
    final next = current.copyWith(unreadCount: unreadCount);
    state = AsyncData(next);
    await _persist(next);
  }

  Future<void> loadMore() async {
    final current = state.valueOrNull;
    if (current == null || !current.hasMore || current.isLoadingMore) return;

    state = AsyncData(current.copyWith(isLoadingMore: true));

    final nextPage = current.page + 1;
    final result = await ref
        .read(notificationsRepositoryProvider)
        .fetchNotifications(page: nextPage);

    final existingIds = current.items.map((e) => e.id).toSet();
    final appended = [
      ...current.items,
      ...result.items.where((i) => !existingIds.contains(i.id)),
    ];

    final next = current.copyWith(
      items: appended,
      hasMore: result.hasMore,
      isLoadingMore: false,
      page: nextPage,
      unreadCount: result.unreadCount ?? current.unreadCount,
    );
    state = AsyncData(next);
    await _persist(next);
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, NotificationsListState>(
      NotificationsNotifier.new,
    );
