import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/models/notification_item.dart';
import 'package:food_app/repositories/notifications_repository.dart';

final notificationsRepositoryProvider = Provider(
  (ref) => NotificationsRepository(),
);

final notificationsProvider = FutureProvider<List<NotificationItem>>((
  ref,
) async {
  final repo = ref.read(notificationsRepositoryProvider);
  return repo.fetchNotifications();
});
