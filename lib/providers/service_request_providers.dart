import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/repositories/service_request_repository.dart';
import 'package:food_app/services/service_request_chat_local_store.dart';

final serviceRequestRepositoryProvider = Provider<ServiceRequestRepository>((ref) {
  return ServiceRequestRepository();
});

final openServiceRequestsProvider =
    StateNotifierProvider<OpenServiceRequestsNotifier, List<ServiceRequestModel>>(
  (ref) => OpenServiceRequestsNotifier(ref.read(serviceRequestRepositoryProvider)),
);

class OpenServiceRequestsNotifier extends StateNotifier<List<ServiceRequestModel>> {
  OpenServiceRequestsNotifier(this._repo) : super(const []);

  final ServiceRequestRepository _repo;
  bool hasLoaded = false;

  Future<void> load({double? latitude, double? longitude}) async {
    try {
      final result = await _repo.openForDrivers(
        latitude: latitude,
        longitude: longitude,
      );
      if (result['success'] == true) {
        state = List<ServiceRequestModel>.from(
          result['requests'] as List<ServiceRequestModel>? ?? const [],
        );
      }
    } finally {
      hasLoaded = true;
    }
  }

  void removeById(int id) {
    state = state.where((r) => r.id != id).toList();
  }
}

final clientServiceRequestsProvider =
    StateNotifierProvider<ClientServiceRequestsNotifier, List<ServiceRequestModel>>(
  (ref) => ClientServiceRequestsNotifier(ref.read(serviceRequestRepositoryProvider)),
);

class ClientServiceRequestsNotifier extends StateNotifier<List<ServiceRequestModel>> {
  ClientServiceRequestsNotifier(this._repo) : super(_peekClientOrEmpty()) {
    unawaited(ensureHydrated());
  }

  final ServiceRequestRepository _repo;
  final _store = ServiceRequestChatLocalStore.instance;
  Future<void>? _hydrateFuture;

  static List<ServiceRequestModel> _peekClientOrEmpty() {
    final peeked = ServiceRequestChatLocalStore.instance.peekClientList();
    if (peeked == null || peeked.isEmpty) return const [];
    final items = <ServiceRequestModel>[];
    for (final map in peeked) {
      try {
        items.add(ServiceRequestModel.fromJson(map));
      } catch (_) {}
    }
    return items;
  }

  /// Disk → memory before first Chats paint.
  Future<void> ensureHydrated() {
    return _hydrateFuture ??= _hydrateFromCache();
  }

  Future<void> _hydrateFromCache() async {
    final cached = await _store.loadClientList();
    if (cached.isEmpty) return;
    final items = <ServiceRequestModel>[];
    for (final map in cached) {
      try {
        items.add(ServiceRequestModel.fromJson(map));
      } catch (_) {}
    }
    if (items.isNotEmpty && state.isEmpty) {
      state = items;
    }
  }

  Future<void> load() async {
    final result = await _repo.clientList();
    if (result['success'] == true) {
      final list = List<ServiceRequestModel>.from(
        result['requests'] as List<ServiceRequestModel>? ?? const [],
      ).where(ChatInboxRules.serviceRequestInInbox).toList();
      state = list;
      await _store.saveClientList(list);
    }
  }

  /// Apply service-requests inbox from GET /home without a second network call.
  Future<void> applyFromHome(List<ServiceRequestModel> requests) async {
    final list = requests.where(ChatInboxRules.serviceRequestInInbox).toList();
    state = list;
    await _store.saveClientList(list);
  }

  /// Insert/update one request so Chats tab appears immediately after create.
  Future<void> upsert(ServiceRequestModel request) async {
    final merged = <ServiceRequestModel>[
      request,
      ...state.where((r) => r.id != request.id),
    ];
    var list = merged.where(ChatInboxRules.serviceRequestInInbox).toList();
    // Guarantee a brand-new open request is visible even if timestamps lag.
    if (request.isOpen &&
        !request.isCancelled &&
        list.every((r) => r.id != request.id)) {
      list = [request, ...list];
    }
    state = list;
    await _store.saveClientList(list);
  }

  Future<void> removeById(int id) async {
    state = state.where((r) => r.id != id).toList();
    await _store.saveClientList(state);
  }
}

final driverServiceRequestsProvider =
    StateNotifierProvider<DriverServiceRequestsNotifier, List<ServiceRequestModel>>(
  (ref) => DriverServiceRequestsNotifier(ref.read(serviceRequestRepositoryProvider)),
);

class DriverServiceRequestsNotifier extends StateNotifier<List<ServiceRequestModel>> {
  DriverServiceRequestsNotifier(this._repo) : super(_peekDriverOrEmpty()) {
    unawaited(ensureHydrated());
  }

  final ServiceRequestRepository _repo;
  final _store = ServiceRequestChatLocalStore.instance;
  Future<void>? _hydrateFuture;

  static List<ServiceRequestModel> _peekDriverOrEmpty() {
    final peeked = ServiceRequestChatLocalStore.instance.peekDriverMine();
    if (peeked == null || peeked.isEmpty) return const [];
    final items = <ServiceRequestModel>[];
    for (final map in peeked) {
      try {
        items.add(ServiceRequestModel.fromJson(map));
      } catch (_) {}
    }
    return items;
  }

  /// Disk → memory before first Messages paint (client chat parity).
  Future<void> ensureHydrated() {
    return _hydrateFuture ??= _hydrateFromCache();
  }

  Future<void> _hydrateFromCache() async {
    final cached = await _store.loadDriverMine();
    if (cached.isEmpty) return;
    final items = <ServiceRequestModel>[];
    for (final map in cached) {
      try {
        items.add(ServiceRequestModel.fromJson(map));
      } catch (_) {}
    }
    if (items.isNotEmpty && state.isEmpty) {
      state = items;
    }
  }

  Future<void> load() async {
    final result = await _repo.driverMine();
    if (result['success'] == true) {
      final list = List<ServiceRequestModel>.from(
        result['requests'] as List<ServiceRequestModel>? ?? const [],
      ).where(ChatInboxRules.serviceRequestInInbox).toList();
      state = list;
      await _store.saveDriverMine(list);
    }
  }
}
