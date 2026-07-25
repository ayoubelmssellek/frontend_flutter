import 'dart:async';
import 'dart:developer' as developer;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import 'package:food_app/config/firebase_database_config.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/repositories/service_request_repository.dart';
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

  static const _logTag = 'SRChat';

  void _log(String message) {
    // Always print in debug so it shows in `flutter run` console.
    if (kDebugMode) {
      // ignore: avoid_print
      print('[$_logTag] $message');
    }
    developer.log(message, name: _logTag);
  }

  final ServiceRequestRepository _repo;
  final ServiceRequestChatLocalStore _store;
  final Connectivity _connectivity;
  final FirebaseDatabase _db;
  final _uuid = const Uuid();

  StreamSubscription<DatabaseEvent>? _sub;
  StreamSubscription<DatabaseEvent>? _metaSub;
  StreamSubscription<List<ConnectivityResult>>? _netSub;
  final _controller = StreamController<List<ServiceRequestMessage>>.broadcast();
  final _requestSyncController = StreamController<String>.broadcast();

  final Map<String, ServiceRequestMessage> _byKey = {};
  final Set<String> _inFlight = {};
  Timer? _pollTimer;
  Timer? _retryTimer;
  int _requestId = 0;
  String? _chatRoomId;
  bool _flushing = false;
  bool _flushAgain = false;
  int _tempSeq = -1;
  /// True while Firebase RTDB is the live channel (no API polling).
  bool _rtdbLive = false;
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

  void start(int requestId, {String? chatRoomId}) {
    final room = chatRoomId?.trim();
    final sameRoom = (room == null || room.isEmpty)
        ? (_chatRoomId == null || _chatRoomId!.isEmpty)
        : room == _chatRoomId;
    if (requestId == _requestId &&
        sameRoom &&
        _rtdbLive &&
        _sub != null) {
      _log('start SKIP already live requestId=$requestId room=$_chatRoomId');
      return;
    }

    _requestId = requestId;
    if (room != null && room.isNotEmpty) {
      _chatRoomId = room;
    }
    final gen = ++_startGen;
    _log(
      'start requestId=$requestId room=${_chatRoomId ?? 'null'} gen=$gen '
      'url=${FirebaseDatabaseConfig.databaseUrl}',
    );

    final peeked = _store.peekMessages(requestId);
    if (peeked != null && peeked.isNotEmpty) {
      _log('local peek messages=${peeked.length}');
      _byKey
        ..clear()
        ..addEntries(peeked.map((m) => MapEntry(_keyFor(m), m)));
      _emit();
    }

    unawaited(_startAsync(requestId, chatRoomId: _chatRoomId, gen: gen));
  }

  Future<bool> _ensureFirebaseAuth() async {
    try {
      _log('firebase auth: requesting custom token…');
      final creds = await _repo.fetchFirebaseCustomToken();
      if (creds == null) {
        _log('firebase auth: FAIL custom-token API returned null');
        return false;
      }

      final token = creds['token']?.toString().trim() ?? '';
      final expectedUid = creds['firebase_uid']?.toString().trim() ?? '';
      if (token.isEmpty || expectedUid.isEmpty) {
        _log('firebase auth: FAIL empty token/uid');
        return false;
      }

      final parts = token.split('.');
      _log(
        'firebase auth: got token parts=${parts.length} '
        'uid=$expectedUid uidLen=${expectedUid.length}',
      );
      if (parts.length != 3) {
        _log('firebase auth: FAIL token is not a 3-part JWT');
        return false;
      }

      final current = FirebaseAuth.instance.currentUser;
      if (current != null &&
          !current.isAnonymous &&
          current.uid == expectedUid) {
        _log('firebase auth: OK already signed in uid=$expectedUid');
        return true;
      }

      // Drop anonymous session before custom-token sign-in.
      if (current != null && current.isAnonymous) {
        _log('firebase auth: signing out anonymous user first');
        await FirebaseAuth.instance.signOut();
      }

      await FirebaseAuth.instance.signInWithCustomToken(token);
      final ok = FirebaseAuth.instance.currentUser?.uid == expectedUid;
      _log(
        'firebase auth: signInWithCustomToken → '
        '${ok ? 'OK' : 'FAIL'} uid=${FirebaseAuth.instance.currentUser?.uid}',
      );
      return ok;
    } catch (e) {
      _log('firebase auth: ERROR $e');
      return false;
    }
  }

  Future<void> _startAsync(
    int requestId, {
    String? chatRoomId,
    required int gen,
  }) async {
    final local = await _store.loadMessages(requestId);
    if (gen != _startGen) return;
    _log('local store loaded=${local.length}');
    if (local.isNotEmpty) {
      for (final m in local) {
        final k = _keyFor(m);
        final existing = _byKey[k];
        if (existing == null || m.isLocalOnly) {
          if (m.localStatus == 'sending') {
            _byKey[k] = m.copyWith(localStatus: 'pending');
          } else {
            _byKey[k] = m;
          }
        }
      }
      _emit();
    }

    await _listenConnectivity();
    if (gen != _startGen) return;

    _log('API history fetch (once on open)…');
    await _loadFromApi(requestId);
    if (gen != _startGen) return;
    await _flushOutbox();
    if (gen != _startGen) return;

    final live = await _attachRtdb(requestId, chatRoomId: chatRoomId);
    if (gen != _startGen) return;
    if (live) {
      _log('MODE = Firebase RTDB live + slow API safety poll');
      _startPollingFallback(requestId, interval: const Duration(seconds: 12));
    } else {
      _log('MODE = API poll fallback (RTDB unavailable)');
      _startPollingFallback(requestId);
    }
  }

  /// Firebase RTDB is the realtime path. Returns true when listening.
  Future<bool> _attachRtdb(int requestId, {String? chatRoomId}) async {
    final room = (chatRoomId ?? _chatRoomId)?.trim() ?? '';
    if (room.isEmpty) {
      _log('RTDB attach SKIP: empty chatRoomId');
      _rtdbLive = false;
      return false;
    }

    final authed = await _ensureFirebaseAuth();
    if (!authed || FirebaseAuth.instance.currentUser == null) {
      _log('RTDB attach SKIP: Firebase Auth failed');
      _rtdbLive = false;
      return false;
    }

    try {
      final path = 'service_request_chats/$room/messages';
      _log(
        'RTDB listen path=$path uid=${FirebaseAuth.instance.currentUser!.uid}',
      );
      final ref = _db.ref(path);
      await _sub?.cancel();
      _sub = ref.onChildAdded.listen((event) {
        final value = event.snapshot.value;
        if (value is Map) {
          final msg = ServiceRequestMessage.fromJson(
            Map<String, dynamic>.from(value),
          );
          if (msg.id > 0) {
            // Skip request-chrome sync for history already loaded via API —
            // otherwise RTDB catch-up storms refresh → start loops.
            final alreadyKnown = _byKey.containsKey('s:${msg.id}');
            _log(
              'RTDB ← msg id=${msg.id} role=${msg.senderRole} '
              'type=${msg.type} body="${_short(msg.body)}"'
              '${alreadyKnown ? ' (known)' : ''}',
            );
            _upsertServerMessage(msg);
            _emit();
            unawaited(_persistCurrent());
            if (!alreadyKnown) {
              _maybeSyncRequestFromMessage(msg);
            }
          }
        }
      }, onError: (Object e) {
        _log('RTDB listen ERROR → API fallback: $e');
        _rtdbLive = false;
        unawaited(_sub?.cancel());
        _sub = null;
        unawaited(_metaSub?.cancel());
        _metaSub = null;
        _startPollingFallback(requestId);
      });

      await _attachRoomMeta(room);

      _rtdbLive = true;
      _log('RTDB LIVE ✓');
      return true;
    } catch (e) {
      _log('RTDB attach ERROR: $e');
      _rtdbLive = false;
      return false;
    }
  }

  Future<void> _attachRoomMeta(String room) async {
    await _metaSub?.cancel();
    final metaPath = 'service_request_chats/$room/meta';
    _log('RTDB listen meta=$metaPath');
    _metaSub = _db.ref(metaPath).onValue.listen((event) {
      final value = event.snapshot.value;
      if (value is! Map) return;
      final map = Map<String, dynamic>.from(value);
      final status = map['status']?.toString() ?? '';
      final updatedAt = map['updatedAt']?.toString() ?? '';
      final fingerprint = '$status|$updatedAt';
      if (fingerprint == _lastMetaFingerprint) return;
      _lastMetaFingerprint = fingerprint;
      _log('RTDB meta ← status=$status updatedAt=$updatedAt');
      _notifyRequestSync('meta:$status');
    }, onError: (Object e) {
      _log('RTDB meta listen ERROR: $e');
    });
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

  String _short(String? s, [int max = 40]) {
    final t = (s ?? '').replaceAll('\n', ' ');
    if (t.length <= max) return t;
    return '${t.substring(0, max)}…';
  }

  Future<void> _listenConnectivity() async {
    await _netSub?.cancel();
    _netSub = _connectivity.onConnectivityChanged.listen((results) {
      if (_requestId <= 0) return;
      final offline = results.every((r) => r == ConnectivityResult.none);
      if (offline) {
        _log('connectivity: offline');
        return;
      }

      _log('connectivity: online rtdbLive=$_rtdbLive');
      unawaited(_flushOutbox());
      unawaited(() async {
        if (_rtdbLive && _sub != null) return;
        final live = await _attachRtdb(_requestId, chatRoomId: _chatRoomId);
        if (!live) {
          await _loadFromApi(_requestId);
          _startPollingFallback(_requestId);
        }
      }());
    });
  }

  void _stopPolling() {
    if (_pollTimer != null) _log('API poll STOP');
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  /// API poll backup. Faster when RTDB is down; slower safety net when RTDB is live.
  void _startPollingFallback(
    int requestId, {
    Duration interval = const Duration(seconds: 8),
  }) {
    _pollTimer?.cancel();
    _log(
      'API poll START every ${interval.inSeconds}s '
      '(rtdbLive=$_rtdbLive)',
    );
    _pollTimer = Timer.periodic(interval, (_) async {
      _log('API poll tick rtdbLive=$_rtdbLive');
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
      _log('API history FAIL success=false key=${result['error_key']}');
      return;
    }
    final list = result['messages'] as List<ServiceRequestMessage>? ?? [];
    _log('API history OK count=${list.length} rtdbLive=$_rtdbLive');

    var sawSyncType = false;
    for (final m in list) {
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
    _reconcilePendingAgainstServer(list);
    _emit();
    await _persistCurrent();
    if (sawSyncType) {
      _notifyRequestSync('api_history');
    }
  }

  void _upsertServerMessage(ServiceRequestMessage server) {
    final clientId = server.resolvedClientMsgId;
    final withSent = server.copyWith(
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
  }) async {
    final clientMsgId = _uuid.v4();
    final tempId = _tempSeq--;
    _log(
      'SEND → role=$senderRole type=$type body="${_short(body)}" '
      'clientMsgId=$clientMsgId rtdbLive=$_rtdbLive',
    );
    final optimistic = ServiceRequestMessage(
      id: tempId,
      type: type,
      body: body,
      senderRole: senderRole,
      createdAt: DateTime.now().toIso8601String(),
      localStatus: 'pending',
      clientMsgId: clientMsgId,
      meta: {'client_msg_id': clientMsgId},
    );

    _byKey[_keyFor(optimistic)] = optimistic;
    _emit();
    await _store.enqueueOutbox(
      requestId: requestId,
      clientMsgId: clientMsgId,
      body: body,
      senderRole: senderRole,
      type: type,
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
    _byKey[key] = existing.copyWith(localStatus: 'pending');
    _emit();
    await _store.enqueueOutbox(
      requestId: _requestId,
      clientMsgId: clientMsgId,
      body: existing.body,
      senderRole: existing.senderRole,
      type: existing.type,
    );
    await _persistCurrent();
    await _deliverOne(
      ServiceRequestChatOutboxEntry(
        requestId: _requestId,
        clientMsgId: clientMsgId,
        body: existing.body,
        senderRole: existing.senderRole,
        type: existing.type,
        enqueuedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  Future<bool> _deliverOne(ServiceRequestChatOutboxEntry entry) async {
    if (_inFlight.contains(entry.clientMsgId)) return false;
    _inFlight.add(entry.clientMsgId);

    final key = 'c:${entry.clientMsgId}';
    try {
      final local = _byKey[key];
      if (local != null) {
        _byKey[key] = local.copyWith(localStatus: 'sending');
        _emit();
      }

      final result = await _repo.sendMessage(
        entry.requestId,
        entry.body,
        clientMsgId: entry.clientMsgId,
        type: entry.type,
      );

      ServiceRequestMessage? server;
      if (result['message'] is ServiceRequestMessage) {
        server = result['message'] as ServiceRequestMessage;
      }

      if (result['success'] == true && server != null) {
        _log(
          'SEND ✓ API id=${server.id} body="${_short(entry.body)}" '
          '(RTDB will push to peer)',
        );
        _upsertServerMessage(
          server.copyWith(
            clientMsgId: entry.clientMsgId,
            meta: {
              ...?server.meta,
              'client_msg_id': entry.clientMsgId,
            },
          ),
        );
        await _store.removeOutbox(entry.clientMsgId);
        _emit();
        await _persistCurrent();
        return true;
      }

      // API may have saved the row even if parse failed — refresh & reconcile.
      if (result['success'] == true) {
        _log('SEND API success but parse null → reload history');
        await _loadFromApi(entry.requestId);
        final stillLocal = _byKey[key]?.isLocalOnly ?? false;
        if (!stillLocal) {
          await _store.removeOutbox(entry.clientMsgId);
          return true;
        }
      }

      final statusCode = result['status_code'];
      final hardFail = statusCode is int && statusCode >= 400;
      final errorKey = result['error_key']?.toString();
      _log(
        'SEND ✗ status=$statusCode hardFail=$hardFail '
        'key=$errorKey body="${_short(entry.body)}"',
      );
      final current = _byKey[key];
      if (current != null && current.isLocalOnly) {
        _byKey[key] = current.copyWith(
          localStatus: hardFail ? 'failed' : 'pending',
        );
        _emit();
        await _persistCurrent();
      }
      // Don't retry negotiation-blocked free chat — composer unlocks after accept.
      if (hardFail &&
          (errorKey == 'api.use_structured_offer_for_price' ||
              errorKey == 'api.chat_locked_until_price_agreed')) {
        await _store.removeOutbox(entry.clientMsgId);
      }
      if (!hardFail) _scheduleRetry();
      return false;
    } finally {
      _inFlight.remove(entry.clientMsgId);
    }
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
