import 'dart:convert';

import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/services/chat_store_scope.dart';
import 'package:food_app/models/client_order_model.dart';
import 'package:food_app/models/order_model.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Order chat local store + outbound queue + inbox list cache.
///
/// In-memory cache makes reopen instant; SharedPreferences survives process death.
class OrderChatLocalStore {
  OrderChatLocalStore._();
  static final OrderChatLocalStore instance = OrderChatLocalStore._();

  String get _outboxKey => 'order_chat.outbox.v1.$chatStoreScope';
  String get _clientListKey => 'order_chat.client_list.v2.$chatStoreScope';
  String get _driverMineKey => 'order_chat.driver_mine.v2.$chatStoreScope';
  String get _clientInboxKey => 'order_chat.client_inbox.v1.$chatStoreScope';
  String get _driverInboxKey => 'order_chat.driver_inbox.v1.$chatStoreScope';

  final Map<int, List<ServiceRequestMessage>> _memMessages = {};
  List<Map<String, dynamic>>? _memClientList;
  List<Map<String, dynamic>>? _memDriverMine;
  List<Map<String, dynamic>>? _memClientInbox;
  List<Map<String, dynamic>>? _memDriverInbox;

  String _messagesKey(int orderId) =>
      'order_chat.msgs.v1.$chatStoreScope.$orderId';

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

  /// After background outbox delivery, upgrade pending local bubble → sent.
  Future<void> markMessageDelivered(
    int orderId,
    String clientMsgId, {
    ServiceRequestMessage? server,
  }) async {
    final current = await loadMessages(orderId);
    if (current.isEmpty && server == null) return;
    final next = <ServiceRequestMessage>[];
    var found = false;
    for (final m in current) {
      if (m.resolvedClientMsgId == clientMsgId) {
        found = true;
        if (server != null) {
          next.add(
            server.copyWith(
              clientMsgId: clientMsgId,
              localStatus: 'sent',
              meta: {
                ...?server.meta,
                'client_msg_id': clientMsgId,
              },
            ),
          );
        } else {
          next.add(m.copyWith(localStatus: 'sent'));
        }
      } else {
        next.add(m);
      }
    }
    if (!found && server == null) {
      // nothing
    } else if (!found && server != null) {
      next.add(
        server.copyWith(
          clientMsgId: clientMsgId,
          localStatus: 'sent',
          meta: {
            ...?server.meta,
            'client_msg_id': clientMsgId,
          },
        ),
      );
    }
    await saveMessages(orderId, next);
  }

  List<ClientOrder>? peekClientOrders() {
    if (_memClientList == null) return null;
    return _parseClientOrders(_memClientList!);
  }

  Future<List<ClientOrder>> loadClientOrders() async {
    final peeked = peekClientOrders();
    if (peeked != null) return peeked;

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
      return _parseClientOrders(list);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveClientOrders(List<ClientOrder> orders) async {
    final list = orders.map((o) {
      final map = o.toJson();
      map['order_id'] = o.displayOrderId;
      return map;
    }).toList();
    _memClientList = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clientListKey, jsonEncode(list));
  }

  List<Order>? peekDriverMine() {
    if (_memDriverMine == null) return null;
    return _parseDriverOrders(_memDriverMine!);
  }

  Future<List<Order>> loadDriverMine() async {
    final peeked = peekDriverMine();
    if (peeked != null) return peeked;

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
      return _parseDriverOrders(list);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveDriverMine(List<Order> orders) async {
    final list = orders.map((o) => o.toJson()).toList();
    _memDriverMine = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_driverMineKey, jsonEncode(list));
  }

  List<ClientOrder>? peekClientInbox() {
    if (_memClientInbox == null) return null;
    return _parseClientOrders(_memClientInbox!)
        .where(ChatInboxRules.clientOrderInInbox)
        .toList();
  }

  Future<List<ClientOrder>> loadClientInbox() async {
    final peeked = peekClientInbox();
    if (peeked != null) return peeked;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_clientInboxKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _memClientInbox = list;
      return _parseClientOrders(list)
          .where(ChatInboxRules.clientOrderInInbox)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveClientInbox(List<ClientOrder> orders) async {
    final live = orders.where(ChatInboxRules.clientOrderInInbox).toList();
    final list = live.map((o) {
      final map = o.toJson();
      map['order_id'] = o.displayOrderId;
      return map;
    }).toList();
    _memClientInbox = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clientInboxKey, jsonEncode(list));
  }

  List<Order>? peekDriverInbox() {
    if (_memDriverInbox == null) return null;
    return _parseDriverOrders(_memDriverInbox!)
        .where(ChatInboxRules.driverOrderInInbox)
        .toList();
  }

  Future<List<Order>> loadDriverInbox() async {
    final peeked = peekDriverInbox();
    if (peeked != null) return peeked;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_driverInboxKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final list = decoded
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _memDriverInbox = list;
      return _parseDriverOrders(list)
          .where(ChatInboxRules.driverOrderInInbox)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveDriverInbox(List<Order> orders) async {
    final live = orders.where(ChatInboxRules.driverOrderInInbox).toList();
    final list = live.map((o) => o.toJson()).toList();
    _memDriverInbox = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_driverInboxKey, jsonEncode(list));
  }

  /// Drop local message bubbles for orders that left the chat inbox.
  Future<void> clearMessagesForOrders(Iterable<int> orderIds) async {
    final prefs = await SharedPreferences.getInstance();
    for (final id in orderIds) {
      _memMessages.remove(id);
      await prefs.remove(_messagesKey(id));
    }
  }

  List<ClientOrder> _parseClientOrders(List<Map<String, dynamic>> raw) {
    final out = <ClientOrder>[];
    for (final map in raw) {
      try {
        final order = ClientOrder.fromJson(map);
        if (!order.isEmpty) out.add(order);
      } catch (_) {}
    }
    return out;
  }

  List<Order> _parseDriverOrders(List<Map<String, dynamic>> raw) {
    final out = <Order>[];
    for (final map in raw) {
      try {
        out.add(Order.fromJson(map));
      } catch (_) {}
    }
    return out;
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
    String type = 'text',
    String caption = '',
  }) async {
    final list = List<OrderChatOutboxEntry>.from(await loadOutbox());
    if (list.any((e) => e.clientMsgId == clientMsgId)) return;
    list.add(
      OrderChatOutboxEntry(
        orderId: orderId,
        clientMsgId: clientMsgId,
        body: body,
        senderRole: senderRole,
        type: type,
        caption: caption.trim(),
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
    this.type = 'text',
    this.caption = '',
  });

  final int orderId;
  final String clientMsgId;
  final String body;
  final String senderRole;
  final String type;
  final String caption;
  final int enqueuedAtMs;

  factory OrderChatOutboxEntry.fromJson(Map<String, dynamic> json) {
    return OrderChatOutboxEntry(
      orderId: int.tryParse('${json['order_id']}') ?? 0,
      clientMsgId: (json['client_msg_id'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      senderRole: (json['sender_role'] ?? 'client').toString(),
      type: (json['type'] ?? 'text').toString(),
      caption: (json['caption'] ?? '').toString(),
      enqueuedAtMs: int.tryParse('${json['enqueued_at_ms']}') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'order_id': orderId,
        'client_msg_id': clientMsgId,
        'body': body,
        'sender_role': senderRole,
        'type': type,
        'caption': caption,
        'enqueued_at_ms': enqueuedAtMs,
      };
}
