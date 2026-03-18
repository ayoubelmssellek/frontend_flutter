import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/models/notification_item.dart';

class NotificationsRepository {
  /// GET /client/notifications
  Future<List<NotificationItem>> fetchNotifications() async {
    try {
      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.get('/client/notifications');

      if (res.statusCode == 200) {
        final data = res.data;
        List<dynamic> notificationsData = [];

        if (data is List) {
          notificationsData = data;
        } else if (data is Map && data['data'] is List) {
          notificationsData = data['data'] as List<dynamic>;
        } else if (data is Map && data['notifications'] is List) {
          notificationsData = data['notifications'] as List<dynamic>;
        }

        final items = <NotificationItem>[];
        for (final item in notificationsData) {
          if (item is Map<String, dynamic>) {
            try {
              items.add(NotificationItem.fromJson(item));
            } catch (e) {
              // skip malformed items
            }
          }
        }

        return items;
      }

      return [];
    } on DioException catch (e) {
      ErrorMapper.handleDioError(e);
      return [];
    } on SocketException {
      return [];
    } catch (_) {
      return [];
    }
  }

  /// POST /client/notifications/{id}/mark-as-read
  /// Adjust the path to match your Laravel routes file if different.
  Future<void> markAsRead(int notificationId) async {
    try {
      await ApiClient.setAuthHeader();
      await ApiClient.dio.post(
        '/client/notifications/$notificationId/mark-as-read',
      );
    } catch (_) {
      // Silently ignored — optimistic UI update already applied
    }
  }
}
