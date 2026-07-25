import 'dart:async';
import 'dart:developer' as developer;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/repositories/order_repository.dart';
import 'package:food_app/repositories/service_request_repository.dart';
import 'package:food_app/services/notifications_local_store.dart';
import 'package:food_app/services/order_chat_local_store.dart';
import 'package:food_app/services/service_request_chat_local_store.dart';

/// Global chat outbox: keeps offline messages until internet returns, then
/// sends them automatically for service-request and order chats (client + driver).
class ChatOutboxSync {
  ChatOutboxSync._();
  static final ChatOutboxSync instance = ChatOutboxSync._();

  final _srRepo = ServiceRequestRepository();
  final _orderRepo = OrderRepository();
  final _srStore = ServiceRequestChatLocalStore.instance;
  final _orderStore = OrderChatLocalStore.instance;
  final _connectivity = Connectivity();

  final _deliveredController =
      StreamController<ChatOutboxDeliveredEvent>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _netSub;

  final Set<String> _inFlight = {};
  bool _started = false;
  bool _flushing = false;
  bool _flushAgain = false;

  /// Open chat controllers listen so UI updates when background flush succeeds.
  Stream<ChatOutboxDeliveredEvent> get deliveredStream =>
      _deliveredController.stream;

  bool isInFlight(String clientMsgId) => _inFlight.contains(clientMsgId);

  void _log(String message) {
    if (kDebugMode) {
      // ignore: avoid_print
      print('[ChatOutboxSync] $message');
    }
    developer.log(message, name: 'ChatOutboxSync');
  }

  /// Call once from client/driver home — safe to call repeatedly.
  Future<void> start() async {
    if (_started) {
      unawaited(flushAll());
      return;
    }
    _started = true;
    await warmCaches();
    await _netSub?.cancel();
    _netSub = _connectivity.onConnectivityChanged.listen((results) {
      final offline = results.every((r) => r == ConnectivityResult.none);
      if (offline) {
        _log('offline');
        return;
      }
      _log('online → flush outbox');
      unawaited(flushAll());
    });
    unawaited(flushAll());
  }

  Future<void> stop() async {
    await _netSub?.cancel();
    _netSub = null;
    _started = false;
  }

  /// Prefetch inbox lists + recent/outbox threads into memory for instant chat open.
  Future<void> warmCaches() async {
    try {
      await Future.wait([
        _srStore.loadClientList(),
        _srStore.loadDriverMine(),
        _orderStore.loadClientOrders(),
        _orderStore.loadDriverMine(),
        // Warm notifications mem so reopen skips prefs wait when possible.
        NotificationsLocalStore.instance.load(),
      ]);

      final srOutbox = await _srStore.loadOutbox();
      final orderOutbox = await _orderStore.loadOutbox();
      final srIds = <int>{
        ...srOutbox.map((e) => e.requestId).where((id) => id > 0),
      };
      final orderIds = <int>{
        ...orderOutbox.map((e) => e.orderId).where((id) => id > 0),
      };

      final clientSr = _srStore.peekClientList() ?? const [];
      for (final map in clientSr.take(30)) {
        final id = int.tryParse('${map['id']}') ?? 0;
        if (id > 0) srIds.add(id);
      }
      final driverSr = _srStore.peekDriverMine() ?? const [];
      for (final map in driverSr.take(30)) {
        final id = int.tryParse('${map['id']}') ?? 0;
        if (id > 0) srIds.add(id);
      }
      for (final o in (_orderStore.peekClientOrders() ?? const []).take(30)) {
        if (o.id > 0) orderIds.add(o.id);
      }
      for (final o in (_orderStore.peekDriverMine() ?? const []).take(30)) {
        if (o.id > 0) orderIds.add(o.id);
      }

      await Future.wait([
        ...srIds.map(_srStore.loadMessages),
        ...orderIds.map(_orderStore.loadMessages),
      ]);
      _log(
        'warmed srThreads=${srIds.length} orderThreads=${orderIds.length} '
        'srOutbox=${srOutbox.length} orderOutbox=${orderOutbox.length}',
      );
    } catch (e) {
      _log('warmCaches error: $e');
    }
  }

  Future<void> flushAll() async {
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    _flushing = true;
    try {
      do {
        _flushAgain = false;
        await _flushServiceRequests();
        await _flushOrders();
      } while (_flushAgain);
    } finally {
      _flushing = false;
      if (_flushAgain) {
        _flushAgain = false;
        unawaited(flushAll());
      }
    }
  }

  Future<void> _flushServiceRequests() async {
    final outbox = await _srStore.loadOutbox();
    final sorted = List<ServiceRequestChatOutboxEntry>.from(outbox)
      ..sort((a, b) => a.enqueuedAtMs.compareTo(b.enqueuedAtMs));
    for (final entry in sorted) {
      await deliverServiceRequest(entry);
    }
  }

  Future<void> _flushOrders() async {
    final outbox = await _orderStore.loadOutbox();
    final sorted = List<OrderChatOutboxEntry>.from(outbox)
      ..sort((a, b) => a.enqueuedAtMs.compareTo(b.enqueuedAtMs));
    for (final entry in sorted) {
      await deliverOrder(entry);
    }
  }

  Future<bool> deliverServiceRequest(ServiceRequestChatOutboxEntry entry) async {
    if (entry.clientMsgId.isEmpty || entry.requestId <= 0) return false;
    if (_inFlight.contains(entry.clientMsgId)) return false;
    _inFlight.add(entry.clientMsgId);
    try {
      final result = await _srRepo.sendMessage(
        entry.requestId,
        entry.body,
        clientMsgId: entry.clientMsgId,
        type: entry.type,
      );

      ServiceRequestMessage? server;
      if (result['message'] is ServiceRequestMessage) {
        server = result['message'] as ServiceRequestMessage;
      }

      if (result['success'] == true) {
        await _srStore.removeOutbox(entry.clientMsgId);
        await _srStore.markMessageDelivered(
          entry.requestId,
          entry.clientMsgId,
          server: server,
        );
        _deliveredController.add(
          ChatOutboxDeliveredEvent.serviceRequest(
            requestId: entry.requestId,
            clientMsgId: entry.clientMsgId,
            server: server,
          ),
        );
        _log('SR delivered request=${entry.requestId} msg=${entry.clientMsgId}');
        return true;
      }

      final statusCode = result['status_code'];
      final hardFail = statusCode is int && statusCode >= 400;
      final errorKey = result['error_key']?.toString();
      if (hardFail &&
          (errorKey == 'api.use_structured_offer_for_price' ||
              errorKey == 'api.chat_locked_until_price_agreed')) {
        await _srStore.removeOutbox(entry.clientMsgId);
      }
      return false;
    } catch (e) {
      _log('SR deliver error: $e');
      return false;
    } finally {
      _inFlight.remove(entry.clientMsgId);
    }
  }

  Future<bool> deliverOrder(OrderChatOutboxEntry entry) async {
    if (entry.clientMsgId.isEmpty || entry.orderId <= 0) return false;
    if (_inFlight.contains(entry.clientMsgId)) return false;
    _inFlight.add(entry.clientMsgId);
    try {
      final result = await _orderRepo.sendOrderMessage(
        entry.orderId,
        entry.body,
        clientMsgId: entry.clientMsgId,
      );

      ServiceRequestMessage? server;
      if (result['message'] is ServiceRequestMessage) {
        server = result['message'] as ServiceRequestMessage;
      }

      if (result['success'] == true) {
        await _orderStore.removeOutbox(entry.clientMsgId);
        await _orderStore.markMessageDelivered(
          entry.orderId,
          entry.clientMsgId,
          server: server,
        );
        _deliveredController.add(
          ChatOutboxDeliveredEvent.order(
            orderId: entry.orderId,
            clientMsgId: entry.clientMsgId,
            server: server,
          ),
        );
        _log('Order delivered order=${entry.orderId} msg=${entry.clientMsgId}');
        return true;
      }

      final statusCode = result['status_code'];
      final hardFail = statusCode is int && statusCode >= 400;
      final errorKey = result['error_key']?.toString();
      if (hardFail &&
          (errorKey == 'api.use_structured_offer_for_price' ||
              errorKey == 'api.chat_locked_until_price_agreed' ||
              errorKey == 'api.chat_not_available' ||
              errorKey == 'api.not_found' ||
              statusCode == 404)) {
        await _orderStore.removeOutbox(entry.clientMsgId);
      }
      return false;
    } catch (e) {
      _log('Order deliver error: $e');
      return false;
    } finally {
      _inFlight.remove(entry.clientMsgId);
    }
  }
}

class ChatOutboxDeliveredEvent {
  const ChatOutboxDeliveredEvent._({
    required this.kind,
    required this.threadId,
    required this.clientMsgId,
    this.server,
  });

  factory ChatOutboxDeliveredEvent.serviceRequest({
    required int requestId,
    required String clientMsgId,
    ServiceRequestMessage? server,
  }) {
    return ChatOutboxDeliveredEvent._(
      kind: ChatOutboxKind.serviceRequest,
      threadId: requestId,
      clientMsgId: clientMsgId,
      server: server,
    );
  }

  factory ChatOutboxDeliveredEvent.order({
    required int orderId,
    required String clientMsgId,
    ServiceRequestMessage? server,
  }) {
    return ChatOutboxDeliveredEvent._(
      kind: ChatOutboxKind.order,
      threadId: orderId,
      clientMsgId: clientMsgId,
      server: server,
    );
  }

  final ChatOutboxKind kind;
  final int threadId;
  final String clientMsgId;
  final ServiceRequestMessage? server;
}

enum ChatOutboxKind { serviceRequest, order }
