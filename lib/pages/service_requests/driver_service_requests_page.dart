import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/config/firebase_database_config.dart';
import 'package:food_app/models/service_request_model.dart';
import 'package:food_app/pages/service_requests/service_request_chat_page.dart';
import 'package:food_app/pages/service_requests/service_request_l10n.dart';
import 'package:food_app/providers/location_provider.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/widgets/service_requests/service_request_shopping_details.dart';

/// Embedded in [DeliveryHomePage] IndexedStack (no nested Scaffold).
class DriverServiceRequestsPage extends ConsumerStatefulWidget {
  const DriverServiceRequestsPage({super.key});

  @override
  ConsumerState<DriverServiceRequestsPage> createState() =>
      _DriverServiceRequestsPageState();
}

class _DriverServiceRequestsPageState
    extends ConsumerState<DriverServiceRequestsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  /// Thin top bar while refreshing — never block list with full-page spinner
  /// when we already have cached / previous data (same as client chats).
  bool _refreshingOpen = false;
  bool _refreshingMine = false;
  bool _openLoadedOnce = false;
  bool _mineLoadedOnce = false;
  final Set<int> _claiming = {};
  StreamSubscription<RemoteMessage>? _fcmSub;
  StreamSubscription<DatabaseEvent>? _rtdbSub;
  StreamSubscription<DatabaseEvent>? _rtdbAddedSub;
  Timer? _apiFallbackTimer;
  bool _rtdbLive = false;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadOpen(silent: true);
      _loadMine(silent: true);
      _listenRealtime();
    });
  }

  void _startApiFallback() {
    if (_apiFallbackTimer != null || _rtdbLive) return;
    _apiFallbackTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted || _rtdbLive) {
        _stopApiFallback();
        return;
      }
      unawaited(_loadOpen(silent: true));
    });
  }

  void _stopApiFallback() {
    _apiFallbackTimer?.cancel();
    _apiFallbackTimer = null;
  }

  Future<void> _listenRealtime() async {
    _fcmSub = FirebaseMessaging.onMessage.listen((msg) {
      final type = msg.data['type']?.toString();
      if (type == 'new_service_request') {
        _loadOpen(silent: true);
      }
    });

    try {
      final eventsRef = FirebaseDatabase.instanceFor(
        app: Firebase.app(),
        databaseURL: FirebaseDatabaseConfig.databaseUrl,
      ).ref('service_request_open_events');
      _rtdbSub = eventsRef.onChildChanged.listen(
        _handleSrOpenEvent,
        onError: (_) => _startApiFallback(),
      );
      _rtdbAddedSub = eventsRef.onChildAdded.listen(
        _handleSrOpenEvent,
        onError: (_) => _startApiFallback(),
      );
    } catch (_) {
      _startApiFallback();
    }
  }

  void _handleSrOpenEvent(DatabaseEvent event) {
    _rtdbLive = true;
    _stopApiFallback();
    final value = event.snapshot.value;
    if (value is! Map) return;
    final id = int.tryParse('${value['serviceRequestId'] ?? ''}');
    final action = value['action']?.toString();
    if (id == null || action == null) return;
    if (action == 'remove_open') {
      ref.read(openServiceRequestsProvider.notifier).removeById(id);
    } else if (action == 'add_open') {
      _loadOpen(silent: true);
    }
  }

  Future<void> _loadOpen({bool silent = false}) async {
    final hasData = ref.read(openServiceRequestsProvider).isNotEmpty;
    if (!silent || (!hasData && !_openLoadedOnce)) {
      if (mounted) setState(() => _refreshingOpen = true);
    }
    final loc = ref.read(selectedLocationProvider) ??
        ref.read(currentLocationProvider).valueOrNull;
    await ref.read(openServiceRequestsProvider.notifier).load(
          latitude: loc?.latitude,
          longitude: loc?.longitude,
        );
    if (mounted) {
      setState(() {
        _refreshingOpen = false;
        _openLoadedOnce = true;
      });
    }
  }

  Future<void> _loadMine({bool silent = false}) async {
    await ref.read(driverServiceRequestsProvider.notifier).ensureHydrated();
    final hasData = ref.read(driverServiceRequestsProvider).isNotEmpty;
    if (!silent || (!hasData && !_mineLoadedOnce)) {
      if (mounted) setState(() => _refreshingMine = true);
    }
    await ref.read(driverServiceRequestsProvider.notifier).load();
    if (mounted) {
      setState(() {
        _refreshingMine = false;
        _mineLoadedOnce = true;
      });
    }
  }

  Future<void> _claim(ServiceRequestModel req) async {
    if (_claiming.contains(req.id)) return;
    setState(() => _claiming.add(req.id));
    try {
      final repo = ref.read(serviceRequestRepositoryProvider);
      final result = await repo.claim(req.id);
      if (!mounted) return;

      if (result['success'] == true && result['request'] is ServiceRequestModel) {
        final claimed = result['request'] as ServiceRequestModel;
        ref.read(openServiceRequestsProvider.notifier).removeById(req.id);
        await _loadMine(silent: true);
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ServiceRequestChatPage(
              requestId: claimed.id,
              isDriver: true,
              initialRequest: claimed,
            ),
          ),
        );
      } else {
        final key = result['error_key']?.toString() ?? '';
        ref.read(openServiceRequestsProvider.notifier).removeById(req.id);
        if (key == 'api.service_request_cancelled') {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(
                srTr(
                  'request_cancelled_by_client_title',
                  'Request cancelled',
                ),
              ),
              content: Text(
                srTr(
                  'request_cancelled_by_client_body',
                  'This request was cancelled by the client.',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(srTr('ok', 'OK')),
                ),
              ],
            ),
          );
        } else if (key == 'api.already_accepted' ||
            key == 'api.service_request_expired') {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(
                key == 'api.service_request_expired'
                    ? srTr('request_expired_title', 'Request expired')
                    : srTr('request_taken_title', 'Already taken'),
              ),
              content: Text(
                key == 'api.service_request_expired'
                    ? srTr(
                        'request_expired_body',
                        'This request is no longer available.',
                      )
                    : srTr(
                        'request_taken_body',
                        'Another driver already accepted this request.',
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(srTr('ok', 'OK')),
                ),
              ],
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                key.isNotEmpty ? key : 'Could not claim request',
              ),
            ),
          );
        }
        _loadOpen(silent: true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Claim failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _claiming.remove(req.id));
    }
  }

  void _openMine(ServiceRequestModel req) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ServiceRequestChatPage(
          requestId: req.id,
          isDriver: true,
          initialRequest: req,
        ),
      ),
    ).then((_) => _loadMine(silent: true));
  }

  @override
  void dispose() {
    _stopApiFallback();
    _tabs.dispose();
    _fcmSub?.cancel();
    _rtdbSub?.cancel();
    _rtdbAddedSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final open = ref.watch(openServiceRequestsProvider);
    final mine = ref.watch(driverServiceRequestsProvider);

    return Directionality(
      textDirection: srTextDirection(context),
      child: Column(
      children: [
        Material(
          color: Colors.white,
          child: TabBar(
            controller: _tabs,
            labelColor: AppColors.primary,
            unselectedLabelColor: AppColors.muted,
            indicatorColor: AppColors.primary,
            tabs: [
              Tab(text: srTr('open_tab', 'Open')),
              Tab(text: srTr('mine_tab', 'Mine')),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              Column(
                children: [
                  if (_refreshingOpen && open.isNotEmpty)
                    const LinearProgressIndicator(minHeight: 2),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () => _loadOpen(silent: false),
                      child: !_openLoadedOnce &&
                              open.isEmpty &&
                              _refreshingOpen
                          ? ListView(
                              children: const [
                                SizedBox(height: 120),
                                Center(child: CircularProgressIndicator()),
                              ],
                            )
                          : open.isEmpty
                              ? ListView(
                                  children: [
                                    const SizedBox(height: 120),
                                    Center(
                                      child: Text(
                                        srTr(
                                          'no_open',
                                          'No open requests nearby',
                                        ),
                                        style: const TextStyle(
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(14),
                                  itemCount: open.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final req = open[index];
                                    final claiming = _claiming.contains(req.id);
                                    return _RequestCard(
                                      request: req,
                                      trailing: ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.primary,
                                          foregroundColor: Colors.white,
                                        ),
                                        onPressed: claiming
                                            ? null
                                            : () => _claim(req),
                                        child: claiming
                                            ? const SizedBox(
                                                width: 16,
                                                height: 16,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : Text(srTr('accept', 'Accept')),
                                      ),
                                    );
                                  },
                                ),
                    ),
                  ),
                ],
              ),
              Column(
                children: [
                  if (_refreshingMine && mine.isNotEmpty)
                    const LinearProgressIndicator(minHeight: 2),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () => _loadMine(silent: false),
                      child: !_mineLoadedOnce &&
                              mine.isEmpty &&
                              _refreshingMine
                          ? ListView(
                              children: const [
                                SizedBox(height: 120),
                                Center(child: CircularProgressIndicator()),
                              ],
                            )
                          : mine.isEmpty
                              ? ListView(
                                  children: [
                                    const SizedBox(height: 120),
                                    Center(
                                      child: Text(
                                        srTr(
                                          'no_mine',
                                          'No claimed requests yet',
                                        ),
                                        style: const TextStyle(
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(14),
                                  itemCount: mine.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) {
                                    final req = mine[index];
                                    return InkWell(
                                      onTap: () => _openMine(req),
                                      child: _RequestCard(request: req),
                                    );
                                  },
                                ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, this.trailing});

  final ServiceRequestModel request;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                request.status.toUpperCase(),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
              const Spacer(),
              if (request.distanceKm != null)
                Text(
                  '${request.distanceKm!.toStringAsFixed(1)} km',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
            ],
          ),
          const SizedBox(height: 8),
          ServiceRequestShoppingDetails(
            request: request,
            compact: true,
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.place_outlined,
                size: 14,
                color: request.addressFull != null
                    ? AppColors.primary
                    : AppColors.muted,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _locationLabel(request),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: request.addressFull != null
                        ? AppColors.body
                        : AppColors.muted,
                    fontWeight: request.addressFull != null
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
          if (request.acceptedQuote != null) ...[
            const SizedBox(height: 6),
            Text(
              '${request.acceptedQuote!.total.toStringAsFixed(2)} DH',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ],
          if (trailing != null) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerRight, child: trailing!),
          ],
        ],
      ),
    );
  }

  String _locationLabel(ServiceRequestModel request) {
    final full = request.addressFull?.trim();
    if (full != null && full.isNotEmpty) return full;
    final approx = request.addressApprox?.trim();
    if (approx != null && approx.isNotEmpty) return approx;
    if (request.isAccepted || request.isDelivered || request.isCompleted) {
      if (request.latitude != null && request.longitude != null) {
        return srTr(
          'map_pin_available',
          'Map pin available — open chat for in-app map',
        );
      }
      return srTr('address_not_set', 'Address not set on this request');
    }
    return srTr('area_hidden', 'Area hidden until price accepted');
  }
}
