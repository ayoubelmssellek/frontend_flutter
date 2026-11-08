import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tracks which chat threads have unseen activity (red dot on Chats tab).
final chatUnreadProvider =
    StateNotifierProvider<ChatUnreadNotifier, Set<String>>(
  (ref) => ChatUnreadNotifier(),
);

class ChatUnreadNotifier extends StateNotifier<Set<String>> {
  ChatUnreadNotifier() : super(const {}) {
    _hydrate();
  }

  static const _prefsKey = 'chat_unread.keys.v1';

  Future<void> _hydrate() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final keys = decoded
          .map((e) => e.toString())
          .where((e) => e.isNotEmpty)
          .toSet();
      if (keys.isNotEmpty) state = keys;
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(state.toList()));
    } catch (_) {}
  }

  static String serviceRequestKey(int id) => 'sr:$id';
  static String orderKey(int id) => 'order:$id';

  bool get hasUnread => state.isNotEmpty;

  Future<void> markServiceRequest(int id) async {
    if (id <= 0) return;
    final key = serviceRequestKey(id);
    if (state.contains(key)) return;
    state = {...state, key};
    await _persist();
  }

  Future<void> markOrder(int id) async {
    if (id <= 0) return;
    final key = orderKey(id);
    if (state.contains(key)) return;
    state = {...state, key};
    await _persist();
  }

  Future<void> clearServiceRequest(int id) async {
    if (id <= 0) return;
    final key = serviceRequestKey(id);
    if (!state.contains(key)) return;
    state = {...state}..remove(key);
    await _persist();
  }

  Future<void> clearOrder(int id) async {
    if (id <= 0) return;
    final key = orderKey(id);
    if (!state.contains(key)) return;
    state = {...state}..remove(key);
    await _persist();
  }

  Future<void> clearAll() async {
    if (state.isEmpty) return;
    state = const {};
    await _persist();
  }

  /// From FCM / notification data payloads.
  Future<void> markFromNotificationData(Map<String, dynamic> data) async {
    final type = data['type']?.toString().toLowerCase() ?? '';
    final screen = data['screen']?.toString().toLowerCase() ?? '';
    final id = int.tryParse('${data['id'] ?? ''}') ?? 0;

    if (type == 'order_chat_message' || screen == 'order_chat') {
      await markOrder(id);
      return;
    }

    if (screen == 'service_request_chat' ||
        screen == 'service_request' ||
        type.startsWith('service_request_')) {
      await markServiceRequest(id);
    }
  }
}
