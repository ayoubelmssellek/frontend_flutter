import 'dart:convert';

import 'package:food_app/models/notification_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Durable notifications list cache (WhatsApp-style instant reopen).
class NotificationsLocalStore {
  NotificationsLocalStore._();
  static final NotificationsLocalStore instance = NotificationsLocalStore._();

  static const _key = 'notifications.list.v1';

  Map<String, dynamic>? _mem;

  Map<String, dynamic>? peek() =>
      _mem == null ? null : Map<String, dynamic>.from(_mem!);

  Future<Map<String, dynamic>?> load() async {
    if (_mem != null) return Map<String, dynamic>.from(_mem!);
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, dynamic>.from(decoded);
      _mem = map;
      return Map<String, dynamic>.from(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> save({
    required List<NotificationItem> items,
    required bool hasMore,
    required int unreadCount,
    required int page,
  }) async {
    final map = <String, dynamic>{
      'items': items.map((e) => e.toJson()).toList(),
      'has_more': hasMore,
      'unread_count': unreadCount,
      'page': page,
    };
    _mem = map;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(map));
  }
}
