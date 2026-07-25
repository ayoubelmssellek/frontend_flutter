import 'dart:convert';

import 'package:food_app/models/service_request_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Order chat local store + outbound queue.
///
/// In-memory cache makes reopen instant; SharedPreferences survives process death.
class OrderChatLocalStore {
  OrderChatLocalStore._();
  static final OrderChatLocalStore instance =
      OrderChatLocalStore._();

  static const _outboxKey = 'order_chat.outbox.v1';
  static const _clientListKey = 'order_chat.client_list.v1';
  static const _driverMineKey = 'order_chat.driver_mine.v1';

  final Map<int, List<ServiceRequestMessage>> _memMessages = {};
  List<Map<String, dynamic>>? _memClientList;
  List<Map<String, dynamic>>? _memDriverMine;

  String _messagesKey(int orderId) => 'order_chat.msgs.v1.$orderId';

  /// Sync peek for instant first paint (WhatsApp-style).
  List<ServiceRequestMessage>? peekMessages(int orderId) {
    final cached = _memMessages[orderId];
    if (cached == null) return null;
    return List<ServiceRequestMessage>.from(cached);
  }

  Future<List<ServiceRequestMessage>> loadMessages(int orderId) async {
    final peeked = peekMessages(orderId);
    if (peeked != null) return peeked;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_messagesKey(orderId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = decoded
          .whereType<Map>()
          .map((e) => ServiceRequestMessage.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .toList();
      _memMessages[orderId] = list;
      return List<ServiceRequestMessage>.from(list);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveMessages(
    int orderId,
    List<ServiceRequestMessage> messages,
  ) async {
    final copy = List<ServiceRequestMessage>.from(messages);
    _memMessages[orderId] = copy;
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(copy.map((m) => m.toLocalJson()).toList());
    await prefs.setString(_messagesKey(orderId), payload);
  }

  List<Map<String, dynamic>>? peekClientList() =>
      _memClientList == null ? null : List<Map<String, dynamic>>.from(_memClientList!);

  Future<List<Map<String, dynamic>>> loadClientList() async {
    if (_memClientList != null) {
      return List<Map<String, dynamic>>.from(_memClientList!);
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_clientListKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _memClientList = list;
      return List<Map<String, dynamic>>.from(list);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveClientList(List<ServiceRequestModel> requests) async {
    final list = requests.map((r) => r.toJson()).toList();
    _memClientList = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clientListKey, jsonEncode(list));
  }

  List<Map<String, dynamic>>? peekDriverMine() =>
      _memDriverMine == null
          ? null
          : List<Map<String, dynamic>>.from(_memDriverMine!);

  Future<List<Map<String, dynamic>>> loadDriverMine() async {
    if (_memDriverMine != null) {
      return List<Map<String, dynamic>>.from(_memDriverMine!);
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_driverMineKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _memDriverMine = list;
      return List<Map<String, dynamic>>.from(list);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveDriverMine(List<ServiceRequestModel> requests) async {
    final list = requests.map((r) => r.toJson()).toList();
    _memDriverMine = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_driverMineKey, jsonEncode(list));
  }

  Future<List<OrderChatOutboxEntry>> loadOutbox() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_outboxKey);
    if (raw == null || raw.isEmpty) return <OrderChatOutboxEntry>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <OrderChatOutboxEntry>[];
      return decoded
          .whereType<Map>()
          .map((e) => OrderChatOutboxEntry.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .where((e) => e.orderId > 0 && e.clientMsgId.isNotEmpty)
          .toList();
    } catch (_) {
      return <OrderChatOutboxEntry>[];
    }
  }

  Future<void> _saveOutbox(List<OrderChatOutboxEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _outboxKey,
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> enqueueOutbox({
    required int orderId,
    required String clientMsgId,
    required String body,
    required String senderRole,
  }) async {
    final list = List<OrderChatOutboxEntry>.from(await loadOutbox());
    if (list.any((e) => e.clientMsgId == clientMsgId)) return;
    list.add(
      OrderChatOutboxEntry(
        orderId: orderId,
        clientMsgId: clientMsgId,
        body: body,
        senderRole: senderRole,
        enqueuedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    await _saveOutbox(list);
  }

  Future<void> removeOutbox(String clientMsgId) async {
    final list = List<OrderChatOutboxEntry>.from(await loadOutbox());
    list.removeWhere((e) => e.clientMsgId == clientMsgId);
    await _saveOutbox(list);
  }
}

class OrderChatOutboxEntry {
  const OrderChatOutboxEntry({
    required this.orderId,
    required this.clientMsgId,
    required this.body,
    required this.senderRole,
    required this.enqueuedAtMs,
  });

  final int orderId;
  final String clientMsgId;
  final String body;
  final String senderRole;
  final int enqueuedAtMs;

  factory OrderChatOutboxEntry.fromJson(Map<String, dynamic> json) {
    return OrderChatOutboxEntry(
      orderId: int.tryParse('${json['order_id']}') ?? 0,
      clientMsgId: (json['client_msg_id'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      senderRole: (json['sender_role'] ?? 'client').toString(),
      enqueuedAtMs: int.tryParse('${json['enqueued_at_ms']}') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'order_id': orderId,
        'client_msg_id': clientMsgId,
        'body': body,
        'sender_role': senderRole,
        'enqueued_at_ms': enqueuedAtMs,
      };
}
