import 'dart:convert';

import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/services/chat_store_scope.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Durable local chat store + outbound queue (WhatsApp offline-first pattern).
///
/// In-memory cache makes reopen instant; SharedPreferences survives process death.
class ServiceRequestChatLocalStore {
  ServiceRequestChatLocalStore._();
  static final ServiceRequestChatLocalStore instance =
      ServiceRequestChatLocalStore._();

  String get _outboxKey => 'sr_chat.outbox.v1.$chatStoreScope';
  String get _clientListKey => 'sr_chat.client_list.v2.$chatStoreScope';
  String get _driverMineKey => 'sr_chat.driver_mine.v2.$chatStoreScope';

  final Map<int, List<ServiceRequestMessage>> _memMessages = {};
  List<Map<String, dynamic>>? _memClientList;
  List<Map<String, dynamic>>? _memDriverMine;

  String _messagesKey(int requestId) =>
      'sr_chat.msgs.v1.$chatStoreScope.$requestId';

  /// Sync peek for instant first paint (WhatsApp-style).
  List<ServiceRequestMessage>? peekMessages(int requestId) {
    final cached = _memMessages[requestId];
    if (cached == null) return null;
    return List<ServiceRequestMessage>.from(cached);
  }

  Future<List<ServiceRequestMessage>> loadMessages(int requestId) async {
    final peeked = peekMessages(requestId);
    if (peeked != null) return peeked;

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_messagesKey(requestId));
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
      _memMessages[requestId] = list;
      return List<ServiceRequestMessage>.from(list);
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveMessages(
    int requestId,
    List<ServiceRequestMessage> messages,
  ) async {
    final copy = List<ServiceRequestMessage>.from(messages);
    _memMessages[requestId] = copy;
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(copy.map((m) => m.toLocalJson()).toList());
    await prefs.setString(_messagesKey(requestId), payload);
  }

  /// After background outbox delivery, upgrade pending local bubble → sent.
  Future<void> markMessageDelivered(
    int requestId,
    String clientMsgId, {
    ServiceRequestMessage? server,
  }) async {
    final current = await loadMessages(requestId);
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
    if (!found && server != null) {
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
    await saveMessages(requestId, next);
  }

  List<Map<String, dynamic>>? peekClientList() =>
      _memClientList == null ? null : List<Map<String, dynamic>>.from(_memClientList!);

  Future<List<Map<String, dynamic>>> loadClientList() async {
    if (_memClientList != null) {
      return _inboxMaps(_memClientList!);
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
      final live = _inboxMaps(list);
      _memClientList = live;
      return live;
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveClientList(List<ServiceRequestModel> requests) async {
    final live =
        requests.where(ChatInboxRules.serviceRequestInInbox).toList();
    final list = live.map((r) => r.toJson()).toList();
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
      return _inboxMaps(_memDriverMine!);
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
      final live = _inboxMaps(list);
      _memDriverMine = live;
      return live;
    } catch (_) {
      return const [];
    }
  }

  List<Map<String, dynamic>> _inboxMaps(List<Map<String, dynamic>> raw) {
    final out = <Map<String, dynamic>>[];
    for (final map in raw) {
      try {
        final r = ServiceRequestModel.fromJson(map);
        if (ChatInboxRules.serviceRequestInInbox(r)) out.add(map);
      } catch (_) {}
    }
    return out;
  }

  Future<void> saveDriverMine(List<ServiceRequestModel> requests) async {
    final live =
        requests.where(ChatInboxRules.serviceRequestInInbox).toList();
    final list = live.map((r) => r.toJson()).toList();
    _memDriverMine = list;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_driverMineKey, jsonEncode(list));
  }

  Future<List<ServiceRequestChatOutboxEntry>> loadOutbox() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_outboxKey);
    if (raw == null || raw.isEmpty) return <ServiceRequestChatOutboxEntry>[];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <ServiceRequestChatOutboxEntry>[];
      return decoded
          .whereType<Map>()
          .map((e) => ServiceRequestChatOutboxEntry.fromJson(
                Map<String, dynamic>.from(e),
              ))
          .where((e) => e.requestId > 0 && e.clientMsgId.isNotEmpty)
          .toList();
    } catch (_) {
      return <ServiceRequestChatOutboxEntry>[];
    }
  }

  Future<void> _saveOutbox(List<ServiceRequestChatOutboxEntry> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _outboxKey,
      jsonEncode(entries.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> enqueueOutbox({
    required int requestId,
    required String clientMsgId,
    required String body,
    required String senderRole,
    String type = 'text',
    String caption = '',
  }) async {
    final list = List<ServiceRequestChatOutboxEntry>.from(await loadOutbox());
    if (list.any((e) => e.clientMsgId == clientMsgId)) return;
    list.add(
      ServiceRequestChatOutboxEntry(
        requestId: requestId,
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
    final list = List<ServiceRequestChatOutboxEntry>.from(await loadOutbox());
    list.removeWhere((e) => e.clientMsgId == clientMsgId);
    await _saveOutbox(list);
  }
}

class ServiceRequestChatOutboxEntry {
  const ServiceRequestChatOutboxEntry({
    required this.requestId,
    required this.clientMsgId,
    required this.body,
    required this.senderRole,
    required this.enqueuedAtMs,
    this.type = 'text',
    this.caption = '',
  });

  final int requestId;
  final String clientMsgId;
  final String body;
  final String senderRole;
  final String type;
  final String caption;
  final int enqueuedAtMs;

  factory ServiceRequestChatOutboxEntry.fromJson(Map<String, dynamic> json) {
    return ServiceRequestChatOutboxEntry(
      requestId: int.tryParse('${json['request_id']}') ?? 0,
      clientMsgId: (json['client_msg_id'] ?? '').toString(),
      body: (json['body'] ?? '').toString(),
      senderRole: (json['sender_role'] ?? 'client').toString(),
      type: (json['type'] ?? 'text').toString(),
      caption: (json['caption'] ?? '').toString(),
      enqueuedAtMs: int.tryParse('${json['enqueued_at_ms']}') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'request_id': requestId,
        'client_msg_id': clientMsgId,
        'body': body,
        'sender_role': senderRole,
        'type': type,
        if (caption.trim().isNotEmpty) 'caption': caption.trim(),
        'enqueued_at_ms': enqueuedAtMs,
      };
}
