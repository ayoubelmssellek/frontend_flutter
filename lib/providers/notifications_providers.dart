import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/notification_item.dart';
import 'package:food_app/repositories/notifications_repository.dart';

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

/// AsyncNotifier — page 1 on open, loadMore on scroll.
class NotificationsNotifier extends AsyncNotifier<NotificationsListState> {
  @override
  Future<NotificationsListState> build() async {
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

  Future<void> markAsRead(String itemId) async {
    final current = state.valueOrNull;
    if (current == null) return;

    final wasUnread =
        current.items.any((item) => item.id == itemId && !item.isRead);

    state = AsyncData(
      current.copyWith(
        items: current.items.map((item) {
          if (item.id == itemId) return item.copyWith(isRead: true);
          return item;
        }).toList(),
        unreadCount: wasUnread
            ? (current.unreadCount > 0 ? current.unreadCount - 1 : 0)
            : current.unreadCount,
      ),
    );

    final id = int.tryParse(itemId);
    if (id != null) {
      await ref.read(notificationsRepositoryProvider).markAsRead(id);
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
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
    });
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

    state = AsyncData(
      current.copyWith(
        items: appended,
        hasMore: result.hasMore,
        isLoadingMore: false,
        page: nextPage,
        unreadCount: result.unreadCount ?? current.unreadCount,
      ),
    );
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, NotificationsListState>(
      NotificationsNotifier.new,
    );
