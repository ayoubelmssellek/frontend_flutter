import 'package:flutter_riverpod/flutter_riverpod.dart';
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

  Future<void> load({double? latitude, double? longitude}) async {
    final result = await _repo.openForDrivers(
      latitude: latitude,
      longitude: longitude,
    );
    if (result['success'] == true) {
      state = List<ServiceRequestModel>.from(
        result['requests'] as List<ServiceRequestModel>? ?? const [],
      );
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
  ClientServiceRequestsNotifier(this._repo) : super(const []) {
    _hydrateFromCache();
  }

  final ServiceRequestRepository _repo;
  final _store = ServiceRequestChatLocalStore.instance;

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
      );
      state = list;
      await _store.saveClientList(list);
    }
  }
}

final driverServiceRequestsProvider =
    StateNotifierProvider<DriverServiceRequestsNotifier, List<ServiceRequestModel>>(
  (ref) => DriverServiceRequestsNotifier(ref.read(serviceRequestRepositoryProvider)),
);

class DriverServiceRequestsNotifier extends StateNotifier<List<ServiceRequestModel>> {
  DriverServiceRequestsNotifier(this._repo) : super(const []) {
    _hydrateFromCache();
  }

  final ServiceRequestRepository _repo;
  final _store = ServiceRequestChatLocalStore.instance;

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
      );
      state = list;
      await _store.saveDriverMine(list);
    }
  }
}
