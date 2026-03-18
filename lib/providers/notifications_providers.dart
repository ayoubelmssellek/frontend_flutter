import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/notification_item.dart';
import 'package:food_app/repositories/notifications_repository.dart';

final notificationsRepositoryProvider = Provider(
  (ref) => NotificationsRepository(),
);

/// AsyncNotifier — supports markAsRead (optimistic) and manual refresh.
/// The bell badge in CustomAppBar uses:
///   ref.watch(notificationsProvider).valueOrNull?.where((i) => !i.isRead).length
class NotificationsNotifier extends AsyncNotifier<List<NotificationItem>> {
  @override
  Future<List<NotificationItem>> build() {
    final repo = ref.read(notificationsRepositoryProvider);
    return repo.fetchNotifications();
  }

  /// Marks a notification as read optimistically then syncs with backend.
  Future<void> markAsRead(String itemId) async {
    final current = state.valueOrNull ?? [];
    // Optimistic update
    state = AsyncData(
      current.map((item) {
        if (item.id == itemId) return item.copyWith(isRead: true);
        return item;
      }).toList(),
    );
    // Sync with backend
    final id = int.tryParse(itemId);
    if (id != null) {
      await ref.read(notificationsRepositoryProvider).markAsRead(id);
    }
  }

  /// Pull-to-refresh: re-fetch from backend.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(notificationsRepositoryProvider).fetchNotifications(),
    );
  }
}

final notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, List<NotificationItem>>(
      NotificationsNotifier.new,
    );
