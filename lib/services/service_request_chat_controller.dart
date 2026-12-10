import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:food_app/config/firebase_database_config.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/repositories/service_request_repository.dart';
import 'package:food_app/services/chat_outbox_sync.dart';
import 'package:food_app/services/service_request_chat_local_store.dart';
import 'package:uuid/uuid.dart';

/// Offline-first chat controller.
///
/// - MySQL/API: history on open + send/outbox
/// - Firebase RTDB: live incoming messages (no continuous API polling)
/// - API poll: fallback only if RTDB is unavailable
class ServiceRequestChatController {
  ServiceRequestChatController({
    ServiceRequestRepository? repository,
    FirebaseDatabase? database,
    ServiceRequestChatLocalStore? store,
    Connectivity? connectivity,
  })  : _repo = repository ?? ServiceRequestRepository(),
        _store = store ?? ServiceRequestChatLocalStore.instance,
        _connectivity = connectivity ?? Connectivity(),
        _db = database ??
            FirebaseDatabase.instanceFor(
              app: Firebase.app(),
              databaseURL: FirebaseDatabaseConfig.databaseUrl,
            );

  final ServiceRequestRepository _repo;
  final ServiceRequestChatLocalStore _store;
  final Connectivity _connectivity;
  final FirebaseDatabase _db;
  final _uuid = const Uuid();

  StreamSubscription<DatabaseEvent>? _sub;
  StreamSubscription<RemoteMessage>? _chatPushSub;
  StreamSubscription<DatabaseEvent>? _metaSub;
  StreamSubscription<List<ConnectivityResult>>? _netSub;
  StreamSubscription<ChatOutboxDeliveredEvent>? _outboxDeliveredSub;
  final _controller = StreamController<List<ServiceRequestMessage>>.broadcast();
  final _requestSyncController = StreamController<String>.broadcast();

  final Map<String, ServiceRequestMessage> _byKey = {};
  Timer? _pollTimer;
  Timer? _retryTimer;
  int _requestId = 0;
  String? _chatRoomId;
  /// Messages older than the request are leftovers from a reused request number.
  DateTime? _openedAt;
  final Set<int> _serverMessageIds = {};
  final Set<int> _liveMessageIds = {};
  bool _historySynced = false;
  DateTime? _historySyncedAt;
  bool _flushing = false;
  bool _flushAgain = false;
  int _tempSeq = -1;
  /// True while Firebase RTDB is the live channel (no API polling).
  bool _rtdbLive = false;
  bool _rtdbAuthRetried = false;
  String? _lastMetaFingerprint;
  int _startGen = 0;

  Stream<List<ServiceRequestMessage>> get messagesStream => _controller.stream;

  /// Fires when offer/status likely changed — page should silently refresh request.
  Stream<String> get requestSyncStream => _requestSyncController.stream;

  List<ServiceRequestMessage> get currentMessages {
    final list = _byKey.values.toList()
      ..sort((a, b) {
        final c = _sortTime(a).compareTo(_sortTime(b));
        if (c != 0) return c;
        return a.id.compareTo(b.id);
      });
    return list;
  }

  int _sortTime(ServiceRequestMessage m) {
    final parsed = DateTime.tryParse(m.createdAt ?? '');
    if (parsed != null) return parsed.millisecondsSinceEpoch;
    return m.id;
  }

  String _keyFor(ServiceRequestMessage m) {
    final clientId = m.resolvedClientMsgId;
    if (clientId != null && clientId.isNotEmpty) return 'c:$clientId';
    if (m.id > 0) return 's:${m.id}';
    return 'l:${m.id}';
  }

  void start(int requestId, {String? chatRoomId, DateTime? openedAt}) {
    if (openedAt != null) {
      _openedAt = openedAt.toUtc();
    }
    final room = chatRoomId?.trim();
    final sameRoom = (room == null || room.isEmpty)
        ? (_chatRoomId == null || _chatRoomId!.isEmpty)
        : room == _chatRoomId;
    if (requestId == _requestId &&
        sameRoom &&
        _rtdbLive &&
        _sub != null) {
      return;
    }
    _rtdbAuthRetried = false;

    _requestId = requestId;
    if (room != null && room.isNotEmpty) {
      _chatRoomId = room;
    }
    final gen = ++_startGen;

    final peeked = _store.peekMessages(requestId);
    if (peeked != null && peeked.isNotEmpty) {
      final visible = [
        for (final m in peeked)
          if (_accept(m)) _bound(m),
      ];
      _byKey
        ..clear()
        ..addEntries(visible.map((m) => MapEntry(_keyFor(m), m)));
      _emit();
      if (visible.length != peeked.length) {
        unawaited(_store.saveMessages(requestId, currentMessages));
      }
    }

    unawaited(_startAsync(requestId, chatRoomId: _chatRoomId, gen: gen));
    _listenChatPush();
  }

  /// The push is already on the phone. Paint this thread from the API at the
  /// same moment instead of waiting for the Firebase child event.
  void _listenChatPush() {
    _chatPushSub ??= FirebaseMessaging.onMessage.listen((message) {
      if (_requestId <= 0) return;
      final data = message.data;
      final type = (data['type'] ?? '').toString();
      final screen = (data['screen'] ?? '').toString();
      final isChat = type == 'service_request_chat_message' ||
          screen == 'service_request_chat';
      if (!isChat) return;
      final id = int.tryParse('${data['id'] ?? ''}') ?? 0;
      if (id != _requestId) return;
      unawaited(_loadFromApi(_requestId));
    });
  }

  /// Drop saved rows from an older request that reused this number.
  void noteOpenedAt(DateTime openedAt) {
    _openedAt = openedAt.toUtc();
    final before = _byKey.length;
    _byKey.removeWhere((_, m) => !_accept(m));
    if (_byKey.length != before) {
      _emit();
      unawaited(_persistCurrent());
    }
  }

  Future<bool> _ensureFirebaseAuth() async {
    return FirebaseAuthService.ensureSignedInForAppUser();
  }

  Future<void> _startAsync(
    int requestId, {
    String? chatRoomId,
    required int gen,
  }) async {
    final local = await _store.loadMessages(requestId);
    if (gen != _startGen) return;
    var droppedOld = false;
    if (local.isNotEmpty) {
      for (final m in local) {
        if (!_accept(m)) {
          droppedOld = true;
          continue;
        }
        final bound = _bound(m);
        final k = _keyFor(bound);
        final existing = _byKey[k];
        if (existing == null || bound.isLocalOnly) {
          if (bound.localStatus == 'sending') {
            _byKey[k] = bound.copyWith(localStatus: 'pending');
          } else {
            _byKey[k] = bound;
          }
        }
      }
      _emit();
    }
    if (droppedOld) {
      unawaited(_persistCurrent());
    }

    await _listenConnectivity();
    if (gen != _startGen) return;

    await _loadFromApi(requestId);
    if (gen != _startGen) return;
    await _flushOutbox();
    if (gen != _startGen) return;

    final live = await _attachRtdb(requestId, chatRoomId: chatRoomId);
    if (gen != _startGen) return;
    if (live) {
      // Firebase is the live path — do not keep querying MySQL/API.
      _stopPolling();
    } else {
      _startPollingFallback(requestId);
    }
  }

  /// Firebase RTDB is the realtime path. Returns true when listening.
  Future<bool> _attachRtdb(int requestId, {String? chatRoomId}) async {
    final room = (chatRoomId ?? _chatRoomId)?.trim() ?? '';
    if (room.isEmpty) {
      _rtdbLive = false;
      return false;
    }

    final authed = await _ensureFirebaseAuth();
    if (!authed || FirebaseAuth.instance.currentUser == null) {
      _rtdbLive = false;
      return false;
    }

    try {
      final path = 'service_request_chats/$room/messages';
      final ref = _db.ref(path);
      await _sub?.cancel();
      _sub = ref.onChildAdded.listen((event) {
        final value = event.snapshot.value;
        if (value is Map) {
          final msg = ServiceRequestMessage.fromJson(
            Map<String, dynamic>.from(value),
          );
          if (_takeRealtime(msg)) {
            // Skip request-chrome sync for history already loaded via API —
            // otherwise RTDB catch-up storms refresh → start loops.
            final alreadyKnown = _byKey.containsKey('s:${msg.id}');
            _upsertServerMessage(msg);
            _emit();
            unawaited(_persistCurrent());
            if (!alreadyKnown) {
              _maybeSyncRequestFromMessage(msg);
            }
          }
        }
      }, onError: (Object e) {
        unawaited(_onRtdbLost(requestId));
      });

      await _attachRoomMeta(room);

      _rtdbLive = true;
      _stopPolling();
      return true;
    } catch (e) {
      _rtdbLive = false;
      return false;
    }
  }

  /// A denied listener means this phone is still Firebase-signed-in as
  /// someone else. Sign in as this account once, then listen again.
  /// If that still fails, load the thread now instead of waiting out the poll.
  Future<void> _onRtdbLost(int requestId) async {
    _rtdbLive = false;
    await _sub?.cancel();
    _sub = null;
    await _metaSub?.cancel();
    _metaSub = null;
    if (!_rtdbAuthRetried) {
      _rtdbAuthRetried = true;
      FirebaseAuthService.forgetAlignedUser();
      final live = await _attachRtdb(requestId, chatRoomId: _chatRoomId);
      if (live) {
        _stopPolling();
        return;
      }
    }
    await _loadFromApi(requestId);
    _startPollingFallback(requestId);
  }

  Future<void> _attachRoomMeta(String room) async {
    await _metaSub?.cancel();
    final metaPath = 'service_request_chats/$room/meta';
    _metaSub = _db.ref(metaPath).onValue.listen((event) {
      final value = event.snapshot.value;
      if (value is! Map) return;
      final map = Map<String, dynamic>.from(value);
      final status = map['status']?.toString() ?? '';
      final updatedAt = map['updatedAt']?.toString() ?? '';
      final fingerprint = '$status|$updatedAt';
      if (fingerprint == _lastMetaFingerprint) return;
      _lastMetaFingerprint = fingerprint;
      _notifyRequestSync('meta:$status');
    }, onError: (Object e) {});
  }

  void _maybeSyncRequestFromMessage(ServiceRequestMessage msg) {
    const syncTypes = {
      'price_offer',
      'quote_accepted',
      'quote_denied',
      'status',
      'system',
    };
    if (syncTypes.contains(msg.type)) {
      _notifyRequestSync('msg:${msg.type}');
    }
  }

  void _notifyRequestSync(String reason) {
    if (_requestSyncController.isClosed) return;
    _requestSyncController.add(reason);
  }

  Future<void> _listenConnectivity() async {
    await _netSub?.cancel();
    _netSub = _connectivity.onConnectivityChanged.listen((results) {
      if (_requestId <= 0) return;
      final offline = results.every((r) => r == ConnectivityResult.none);
      if (offline) {
        return;
      }

      unawaited(_flushOutbox());
      unawaited(ChatOutboxSync.instance.flushAll());
      unawaited(() async {
        if (_rtdbLive && _sub != null) return;
        final live = await _attachRtdb(_requestId, chatRoomId: _chatRoomId);
        if (live) {
          _stopPolling();
        } else {
          await _loadFromApi(_requestId);
          _startPollingFallback(_requestId);
        }
      }());
    });

    await _outboxDeliveredSub?.cancel();
    _outboxDeliveredSub =
        ChatOutboxSync.instance.deliveredStream.listen((event) {
      if (event.kind != ChatOutboxKind.serviceRequest) return;
      if (event.threadId != _requestId) return;
      _applyDelivered(event.clientMsgId, event.server);
    });
  }

  void _applyDelivered(String clientMsgId, ServiceRequestMessage? server) {
    final key = 'c:$clientMsgId';
    if (server != null && server.id > 0) {
      _upsertServerMessage(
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
      final cur = _byKey[key];
      if (cur != null && cur.isLocalOnly) {
        _byKey[key] = cur.copyWith(localStatus: 'sent');
      }
    }
    _emit();
    unawaited(_persistCurrent());
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// API poll only when RTDB is unavailable. Never while Firebase is live.
  void _startPollingFallback(
    int requestId, {
    Duration interval = const Duration(seconds: 15),
  }) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(interval, (_) async {
      if (_rtdbLive) {
        _stopPolling();
        return;
      }
      await _loadFromApi(requestId);
      await _flushOutbox();
    });
  }

  void _scheduleRetry([Duration delay = const Duration(seconds: 2)]) {
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, () {
      if (_requestId > 0) unawaited(_flushOutbox());
    });
  }

  void _reconcilePendingAgainstServer(List<ServiceRequestMessage> server) {
    final pending = _byKey.values.where((m) => m.isLocalOnly).toList();
    for (final p in pending) {
      final clientId = p.resolvedClientMsgId;
      ServiceRequestMessage? match;
      for (final s in server) {
        if (p.type == 'text' && s.type != 'text') continue;
        if (p.type != 'text' && s.type != p.type) continue;
        if (clientId != null &&
            clientId.isNotEmpty &&
            s.resolvedClientMsgId == clientId) {
          match = s;
          break;
        }
        if (s.senderRole == p.senderRole &&
            s.body == p.body &&
            (s.type == 'text' || s.type == p.type)) {
          final st = DateTime.tryParse(s.createdAt ?? '');
          final pt = DateTime.tryParse(p.createdAt ?? '');
          // Wide window: local "Sending…" often outlives a successful API save.
          if (st == null ||
              pt == null ||
              st.difference(pt).abs() < const Duration(hours: 24)) {
            match = s;
            break;
          }
        }
      }
      if (match != null) {
        _byKey.remove(_keyFor(p));
        if (clientId != null && clientId.isNotEmpty) {
          unawaited(_store.removeOutbox(clientId));
        }
        _upsertServerMessage(
          match.copyWith(
            clientMsgId: clientId ?? match.resolvedClientMsgId,
            localStatus: 'sent',
          ),
        );
      }
    }

    _markOrphanPendingFailed();
  }

  /// Local bubbles stuck on Sending without an outbox row → failed (tap retry).
  void _markOrphanPendingFailed() {
    final now = DateTime.now();
    for (final entry in _byKey.entries.toList()) {
      final m = entry.value;
      if (!m.isPending) continue;
      final created = DateTime.tryParse(m.createdAt ?? '');
      if (created == null) continue;
      if (now.difference(created) < const Duration(seconds: 45)) continue;
      final clientId = m.resolvedClientMsgId;
      _byKey[entry.key] = m.copyWith(localStatus: 'failed');
      if (clientId != null && clientId.isNotEmpty) {
        // Keep outbox so retry can pick it up; status shows failed for UX.
      }
    }
  }

  Future<void> _loadFromApi(int requestId) async {
    final result = await _repo.getMessages(requestId);
    if (result['success'] != true) {
      return;
    }
    final list = result['messages'] as List<ServiceRequestMessage>? ?? [];

    var sawSyncType = false;
    for (final m in list) {
      if (!_accept(m)) continue;
      final key = m.id > 0 ? 's:${m.id}' : _keyFor(m);
      final isNew = !_byKey.containsKey(key);
      _upsertServerMessage(m);
      if (isNew &&
          const {
            'price_offer',
            'quote_accepted',
            'quote_denied',
            'status',
            'system',
          }.contains(m.type)) {
        sawSyncType = true;
      }
    }
    _applyAuthoritativeHistory(list);
    _reconcilePendingAgainstServer(list);
    _emit();
    await _persistCurrent();
    if (sawSyncType) {
      _notifyRequestSync('api_history');
    }
  }

  bool _accept(ServiceRequestMessage m) =>
      m.belongsInThread(threadId: _requestId, openedAt: _openedAt);

  ServiceRequestMessage _bound(ServiceRequestMessage m) =>
      m.threadId == _requestId ? m : m.copyWith(threadId: _requestId);

  /// Server history is the confirmed set. Pending sends stay. A confirmed row
  /// the server does not have for this request is not shown.
  void _applyAuthoritativeHistory(List<ServiceRequestMessage> server) {
    final ids = <int>{
      for (final m in server)
        if (m.id > 0 && _accept(m)) m.id,
    };
    _serverMessageIds
      ..clear()
      ..addAll(ids);
    _historySynced = true;
    _historySyncedAt = DateTime.now().toUtc();
    final fullHistory = server.length < 200;
    final maxId = ids.isEmpty ? 0 : ids.reduce((a, b) => a > b ? a : b);
    _byKey.removeWhere((_, m) {
      if (!_accept(m)) return true;
      if (m.id <= 0 || m.isPending || m.isFailed) return false;
      if (_liveMessageIds.contains(m.id) || ids.contains(m.id)) return false;
      if (!fullHistory && m.id > maxId) return false;
      return true;
    });
  }

  /// Realtime may replay every child already in the room. Only a row for this
  /// request, or one that arrives after history was loaded, is kept.
  bool _takeRealtime(ServiceRequestMessage msg) {
    if (msg.id <= 0 || !_accept(msg)) return false;
    if (!_historySynced) return true;
    if (_serverMessageIds.contains(msg.id) || _liveMessageIds.contains(msg.id)) {
      return true;
    }
    final maxKnown = _serverMessageIds.isEmpty
        ? 0
        : _serverMessageIds.reduce((a, b) => a > b ? a : b);
    if (msg.id > maxKnown) {
      _liveMessageIds.add(msg.id);
      return true;
    }
    final at = DateTime.tryParse(msg.createdAt ?? '')?.toUtc();
    final syncedAt = _historySyncedAt;
    if (at == null || syncedAt == null) return false;
    if (at.isBefore(syncedAt.subtract(const Duration(seconds: 5)))) {
      return false;
    }
    _liveMessageIds.add(msg.id);
    return true;
  }

  void _upsertServerMessage(ServiceRequestMessage server) {
    final clientId = server.resolvedClientMsgId;
    final withSent = _bound(server).copyWith(
      localStatus: 'sent',
      clientMsgId: clientId,
      meta: {
        ...?server.meta,
        if (clientId != null) 'client_msg_id': clientId,
      },
    );

    if (clientId != null && clientId.isNotEmpty) {
      _byKey.removeWhere((k, v) => v.resolvedClientMsgId == clientId);
    }
    if (server.id > 0) {
      _byKey.removeWhere((k, v) => v.id == server.id && v.id > 0);
      _byKey['s:${server.id}'] = withSent;
    } else {
      _byKey[_keyFor(withSent)] = withSent;
    }
  }

  Future<void> _persistCurrent() async {
    if (_requestId <= 0) return;
    await _store.saveMessages(_requestId, currentMessages);
  }

  void _emit() {
    if (!_controller.isClosed) {
      _controller.add(currentMessages);
    }
  }

  Future<ServiceRequestMessage> send(
    int requestId,
    String body, {
    required String senderRole,
    String type = 'text',
    String caption = '',
  }) async {
    final clientMsgId = _uuid.v4();
    final tempId = _tempSeq--;
    final note = caption.trim();
    final optimistic = ServiceRequestMessage(
      id: tempId,
      type: type,
      body: body,
      senderRole: senderRole,
      createdAt: DateTime.now().toIso8601String(),
      threadId: requestId,
      localStatus: 'pending',
      clientMsgId: clientMsgId,
      meta: {
        'client_msg_id': clientMsgId,
        if (note.isNotEmpty) 'caption': note,
      },
    );

    _byKey[_keyFor(optimistic)] = optimistic;
    _emit();
    await _store.enqueueOutbox(
      requestId: requestId,
      clientMsgId: clientMsgId,
      body: body,
      senderRole: senderRole,
      type: type,
      caption: note,
    );
    await _persistCurrent();

    // Deliver THIS message now — never wait behind older outbox failures.
    await _deliverOne(
      ServiceRequestChatOutboxEntry(
        requestId: requestId,
        clientMsgId: clientMsgId,
        body: body,
        senderRole: senderRole,
        type: type,
        caption: note,
        enqueuedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );

    // Also drain any other pending for this chat.
    unawaited(_flushOutbox());

    return _byKey.values.firstWhere(
      (m) => m.resolvedClientMsgId == clientMsgId,
      orElse: () => optimistic,
    );
  }

  Future<void> retryFailed(String clientMsgId) async {
    final key = 'c:$clientMsgId';
    final existing = _byKey[key];
    if (existing == null) return;
    final note = existing.meta?['caption']?.toString().trim() ?? '';
    _byKey[key] = existing.copyWith(localStatus: 'pending');
    _emit();
    await _store.enqueueOutbox(
      requestId: _requestId,
      clientMsgId: clientMsgId,
      body: existing.body,
      senderRole: existing.senderRole,
      type: existing.type,
      caption: note,
    );
    await _persistCurrent();
    await _deliverOne(
      ServiceRequestChatOutboxEntry(
        requestId: _requestId,
        clientMsgId: clientMsgId,
        body: existing.body,
        senderRole: existing.senderRole,
        type: existing.type,
        caption: note,
        enqueuedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<bool> _deliverOne(ServiceRequestChatOutboxEntry entry) async {
    if (ChatOutboxSync.instance.isInFlight(entry.clientMsgId)) return false;

    final key = 'c:${entry.clientMsgId}';
    final local = _byKey[key];
    if (local != null) {
      _byKey[key] = local.copyWith(localStatus: 'sending');
      _emit();
    }

    final ok = await ChatOutboxSync.instance.deliverServiceRequest(entry);
    if (ok) {
      _applyDelivered(entry.clientMsgId, null);
      // Prefer store/server merge if available after deliver.
      final refreshed = await _store.loadMessages(entry.requestId);
      for (final m in refreshed) {
        if (m.resolvedClientMsgId == entry.clientMsgId) {
          _upsertServerMessage(m.copyWith(localStatus: 'sent'));
          break;
        }
      }
      _emit();
      await _persistCurrent();
      return true;
    }

    final current = _byKey[key];
    if (current != null && current.isLocalOnly) {
      _byKey[key] = current.copyWith(localStatus: 'pending');
      _emit();
      await _persistCurrent();
    }
    _scheduleRetry();
    return false;
  }

  Future<void> _flushOutbox() async {
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    _flushing = true;
    try {
      do {
        _flushAgain = false;
        final outbox = await _store.loadOutbox();
        final mine = outbox.where((e) => e.requestId == _requestId).toList()
          ..sort((a, b) => a.enqueuedAtMs.compareTo(b.enqueuedAtMs));

        // Deliver each independently — one failure must not block the rest.
        for (final entry in mine) {
          await _deliverOne(entry);
        }
      } while (_flushAgain);
    } finally {
      _flushing = false;
      if (_flushAgain) {
        _flushAgain = false;
        unawaited(_flushOutbox());
      }
    }
  }

  Future<void> stop() async {
    _rtdbLive = false;
    await _sub?.cancel();
    _sub = null;
    await _metaSub?.cancel();
    _metaSub = null;
    await _netSub?.cancel();
    _netSub = null;
    await _outboxDeliveredSub?.cancel();
    _outboxDeliveredSub = null;
    await _chatPushSub?.cancel();
    _chatPushSub = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    _lastMetaFingerprint = null;
  }

  Future<void> dispose() async {
    await stop();
    _byKey.clear();
    await _controller.close();
    await _requestSyncController.close();
  }
}
