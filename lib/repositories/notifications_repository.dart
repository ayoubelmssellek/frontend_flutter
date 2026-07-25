import 'dart:io';
import 'package:dio/dio.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/models/notification_item.dart';

class NotificationsPageResult {
  const NotificationsPageResult({
    required this.items,
    required this.hasMore,
    required this.page,
    this.unreadCount,
  });

  final List<NotificationItem> items;
  final bool hasMore;
  final int page;
  final int? unreadCount;
}

class NotificationsRepository {
  static const int pageSize = 10;

  /// GET /client/notifications?page=&per_page=10
  Future<NotificationsPageResult> fetchNotifications({int page = 1}) async {
    try {
      await ApiClient.setAuthHeader();

      final res = await ApiClient.dio.get(
        '/client/notifications',
        queryParameters: {
          'page': page,
          'per_page': pageSize,
        },
      );

      if (res.statusCode != 200) {
        return const NotificationsPageResult(
          items: [],
          hasMore: false,
          page: 1,
        );
      }

      final data = res.data;
      List<dynamic> notificationsData = [];
      bool hasMore = false;
      int? unreadCount;

      if (data is List) {
        // Legacy full-list response
        notificationsData = data;
        hasMore = false;
      } else if (data is Map) {
        if (data['data'] is List) {
          notificationsData = data['data'] as List<dynamic>;
        } else if (data['notifications'] is List) {
          notificationsData = data['notifications'] as List<dynamic>;
        }

        final meta = data['meta'];
        if (meta is Map) {
          hasMore = meta['has_more'] == true;
        } else {
          hasMore = notificationsData.length >= pageSize;
        }

        final rawUnread = data['unread_count'];
        if (rawUnread is int) {
          unreadCount = rawUnread;
        } else if (rawUnread != null) {
          unreadCount = int.tryParse(rawUnread.toString());
        }
      }

      final items = <NotificationItem>[];
      for (final item in notificationsData) {
        if (item is Map) {
          try {
            items.add(
              NotificationItem.fromJson(Map<String, dynamic>.from(item)),
            );
          } catch (_) {}
        }
      }

      return NotificationsPageResult(
        items: items,
        hasMore: hasMore,
        page: page,
        unreadCount: unreadCount,
      );
    } on DioException catch (e) {
      ErrorMapper.handleDioError(e);
      return NotificationsPageResult(items: [], hasMore: false, page: page);
    } on SocketException {
      return NotificationsPageResult(items: [], hasMore: false, page: page);
    } catch (_) {
      return NotificationsPageResult(items: [], hasMore: false, page: page);
    }
  }

  /// POST /client/notifications/{id}/mark-as-read
  Future<void> markAsRead(int notificationId) async {
    try {
      await ApiClient.setAuthHeader();
      await ApiClient.dio.post(
        '/client/notifications/$notificationId/mark-as-read',
      );
    } catch (_) {
      // Silently ignored; optimistic UI update already applied
    }
  }
}
