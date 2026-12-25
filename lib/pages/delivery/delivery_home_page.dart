import 'dart:async';
import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/core/token_refresh_service.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/services/account_ban_service.dart';
import 'package:food_app/services/error_handler_service.dart';
import '../../models/order_model.dart';
import '../../providers/delivery_providers.dart';
import '../../providers/auth_providers.dart';
import '../../providers/tracking_provider.dart';
import 'package:food_app/services/chat_outbox_sync.dart';
import 'package:food_app/services/delivery/delivery_driver_id_resolver.dart';
import '../../services/delivery/driver_client_tracking_flow.dart';
import '../../services/delivery/driver_client_tracking_pause_state.dart';
import '../../services/delivery/driver_ops_reporter.dart';
import '../../services/delivery/delivery_orders_bootstrap.dart';
import 'available_orders_page.dart';
import 'my_orders_page.dart';
import 'delivery_profile_page.dart';
import 'package:food_app/router/app_router.dart';
import 'not_approved_page.dart';
import 'package:food_app/pages/delivery/driver_messages_page.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:food_app/widgets/home_page/client_floating_nav_bar.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_status_chrome.dart';

// MODIFIED: Simplified NetworkService for Delivery Page
class DeliveryNetworkService {
  final Connectivity _connectivity = Connectivity();

  Future<bool> isConnected() async {
    final connectivityResult = await _connectivity.checkConnectivity();
    return connectivityResult != ConnectivityResult.none;
  }

  Stream<bool> get connectionStream {
    return _connectivity.onConnectivityChanged.map((
      List<ConnectivityResult> results,
    ) {
      return results.any((result) => result != ConnectivityResult.none);
    });
  }
}

// Delivery Home State Provider
final deliveryHomeStateProvider =
    StateNotifierProvider<DeliveryHomeStateNotifier, DeliveryHomeState>((ref) {
      return DeliveryHomeStateNotifier(ref);
    });

class DeliveryHomeState {
  final bool isLoading;
  final bool isLoggedIn;
  final Map<String, dynamic>? userData;
  final String? errorMessage;
  final bool hasTokenError;
  final bool hasSetInitialStatus;
  final bool hasBootstrappedOrders;

  const DeliveryHomeState({
    this.isLoading = true,
    this.isLoggedIn = false,
    this.userData,
    this.errorMessage,
    this.hasTokenError = false,
    this.hasSetInitialStatus = false,
    this.hasBootstrappedOrders = false,
  });

  DeliveryHomeState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    Map<String, dynamic>? userData,
    Object? errorMessage = _keepError,
    bool? hasTokenError,
    bool? hasSetInitialStatus,
    bool? hasBootstrappedOrders,
  }) {
    return DeliveryHomeState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userData: userData ?? this.userData,
      errorMessage: identical(errorMessage, _keepError)
          ? this.errorMessage
          : errorMessage as String?,
      hasTokenError: hasTokenError ?? this.hasTokenError,
      hasSetInitialStatus: hasSetInitialStatus ?? this.hasSetInitialStatus,
      hasBootstrappedOrders:
          hasBootstrappedOrders ?? this.hasBootstrappedOrders,
    );
  }
}

const Object _keepError = Object();

class DeliveryHomeStateNotifier extends StateNotifier<DeliveryHomeState> {
  final Ref ref;
  bool _loadInFlight = false;

  DeliveryHomeStateNotifier(this.ref) : super(const DeliveryHomeState()) {
    ref.listen<bool>(authStateProvider, (previous, next) {
      if (next == true) {
        _loadUserData();
      } else {
        ref.read(deliveryOrdersBootstrappedProvider.notifier).state = false;
        ref.read(myOrdersLoadRequestProvider.notifier).state = 0;
        state = state.copyWith(
          isLoggedIn: false,
          userData: null,
          isLoading: false,
          hasTokenError: false,
          hasSetInitialStatus: false,
          hasBootstrappedOrders: false,
        );
      }
    });

    _initialize();
  }

  Future<void> _initialize() async {
    await _checkAuthStatus();
  }

  Future<void> _checkAuthStatus() async {
    try {
      // Cold start may open DeliveryHome before authStateProvider is flipped.
      var isLogged = ref.read(authStateProvider);
      if (!isLogged) {
        await ref.read(appStartProvider.future);
        isLogged = ref.read(authStateProvider);
      }

      state = state.copyWith(
        isLoading: true,
        isLoggedIn: isLogged,
        hasTokenError: false,
      );

      if (isLogged) {
        await _loadUserData();
      } else {
        state = state.copyWith(isLoading: false);
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'delivery_home_page.failed_to_check_auth'.tr(),
        hasTokenError: false,
      );
    }
  }

  Future<void> _loadUserData() async {
    if (_loadInFlight) return;
    _loadInFlight = true;
    final keepVisibleProfile = state.userData != null;
    try {
      if (!keepVisibleProfile) {
        state = state.copyWith(isLoading: true, hasTokenError: false);
      }

      // Bypass cached FutureProvider — stale failed /me after login caused false errors.
      ref.invalidate(currentUserProvider);
      var result = await ref.read(authRepositoryProvider).getCurrentUser(
            caller: 'deliveryHomeState._loadUserData',
          );

      // Like client: if /me fails auth, try one silent refresh then retry once.
      if (result['success'] != true) {
        final errorKey = ErrorMapper.extractMessageKey(result) ?? '';
        final message = result['message']?.toString() ?? '';
        if (_isAuthFailure(errorKey, message)) {
          final refreshed =
              await TokenRefreshService.ensureFreshToken(force: true);
          if (refreshed != null && refreshed.isNotEmpty) {
            ref.invalidate(currentUserProvider);
            result = await ref.read(authRepositoryProvider).getCurrentUser(
                  caller: 'deliveryHomeState._loadUserData.afterRefresh',
                );
          }
        }
      }

      if (result['success'] == true && result['data'] != null) {
        DeliveryOrdersBootstrap.applyDriverSessionFromProfile(ref, result);
        await DeliveryOrdersBootstrap.prefetchOrders(ref);
        ref.read(deliveryOrdersBootstrappedProvider.notifier).state = true;
        state = state.copyWith(
          userData: result,
          isLoading: false,
          errorMessage: null,
          isLoggedIn: true,
          hasTokenError: false,
          hasSetInitialStatus: true,
          hasBootstrappedOrders: true,
        );
      } else {
        final errorKey = ErrorMapper.extractMessageKey(result) ?? '';
        final message = result['message']?.toString() ?? '';
        final display = errorKey.isNotEmpty
            ? errorKey.tr()
            : (message.isNotEmpty
                ? message
                : 'delivery_home_page.failed_to_load_user_data'.tr());
        await _keepDashboardOrShowError(display);
      }
    } catch (e) {
      await _keepDashboardOrShowError(ErrorHandlerService.getErrorMessage(e));
    } finally {
      _loadInFlight = false;
    }
  }

  /// A failed /me must not blank the screen and reload forever.
  /// Keep the open dashboard, or the last saved profile, and stop.
  Future<void> _keepDashboardOrShowError(String message) async {
    if (state.userData != null) {
      state = state.copyWith(
        isLoading: false,
        isLoggedIn: true,
        hasTokenError: false,
        errorMessage: null,
      );
      return;
    }

    final restored = await _restoreCachedProfile();
    if (restored) return;

    state = state.copyWith(
      isLoading: false,
      isLoggedIn: false,
      errorMessage: message,
      hasTokenError: false,
    );
  }

  Future<bool> _restoreCachedProfile() async {
    try {
      const storage = FlutterSecureStorage();
      final raw = await storage.read(key: 'userData');
      if (raw == null || raw.isEmpty) return false;
      final decoded = json.decode(raw);
      if (decoded is! Map) return false;
      final map = Map<String, dynamic>.from(decoded);
      final wrapped = map['data'] is Map
          ? map
          : <String, dynamic>{'success': true, 'data': map};
      DeliveryOrdersBootstrap.applyDriverSessionFromProfile(ref, wrapped);
      state = state.copyWith(
        userData: wrapped,
        isLoading: false,
        isLoggedIn: true,
        errorMessage: null,
        hasTokenError: false,
        hasSetInitialStatus: true,
      );
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isAuthFailure(String errorKey, String message) {
    if (errorKey == 'error.unauthorized_app') return false;
    if (ErrorHandlerService.isTokenError(errorKey) ||
        ErrorHandlerService.isTokenError(message)) {
      return true;
    }
    return ErrorMapper.getMessageType(errorKey) == 'token_error' ||
        errorKey == 'auth.errors.unauthenticated' ||
        errorKey == 'api.error_unauthenticated';
  }

  Future<void> refreshProfile() async {
    if (state.isLoggedIn) {
      await _loadUserData();
    } else {
      await _checkAuthStatus();
    }
  }

  void clearError() {
    state = state.copyWith(errorMessage: null, hasTokenError: false);
  }

  void setInitialStatusCompleted() {
    state = state.copyWith(hasSetInitialStatus: true);
  }
}

class DeliveryHomePage extends ConsumerStatefulWidget {
  const DeliveryHomePage({
    super.key,
    this.initialTab = 0,
    this.fromNotApproved = false,
  });
  final int initialTab;
  final bool fromNotApproved;

  @override
  ConsumerState<DeliveryHomePage> createState() => _DeliveryHomePageState();
}

class _DeliveryHomePageState extends ConsumerState<DeliveryHomePage> {
  int _currentIndex = 0;
  bool _isTogglingStatus = false;
  bool _locationPrivacyBusy = false;
  bool _hasHandledTokenNavigation = false;
  bool _isCheckingStatus = false;
  bool _hasProcessedFromNotApproved = false;
  // MODIFIED: Simplified network service
  final DeliveryNetworkService _networkService = DeliveryNetworkService();
  StreamSubscription<bool>? _connectionSubscription;
  bool _hasInternet = true;

  final List<Widget> _pages = [
    const AvailableOrdersPage(),
    const DriverMessagesPage(),
    const MyOrdersPage(),
    const DeliveryProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;

    _initConnectivity();
    unawaited(_syncLocationPrivacyButton());

    if (widget.fromNotApproved) {
      _checkStatusAfterVerification();
    }
  }

  @override
  void dispose() {
    _hasHandledTokenNavigation = false;
    _hasProcessedFromNotApproved = false;

    _connectionSubscription?.cancel();

    super.dispose();
  }

  // MODIFIED: Initialize connectivity monitoring
  Future<void> _initConnectivity() async {
    // Check initial connection
    _hasInternet = await _networkService.isConnected();
    unawaited(ChatOutboxSync.instance.start());

    // Listen for changes
    _connectionSubscription = _networkService.connectionStream.listen(
      (hasConnection) {
        if (!mounted) return;

        setState(() {
          _hasInternet = hasConnection;
        });
        if (hasConnection) {
          unawaited(ChatOutboxSync.instance.flushAll());
        }
      },
      onError: (error) {
        if (mounted) {
          setState(() {
            _hasInternet = false;
          });
        }
      },
    );
  }

  // MODIFIED: Build No Internet Widget (simple)
  Widget _buildNoInternetWidget() {
    return Scaffold(
      backgroundColor: greyBg,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Simple WiFi Off Icon
              Icon(Icons.wifi_off_rounded, size: 80, color: AppColors.primary),

              const SizedBox(height: 24),

              // Simple Title
              Text(
                ('common.no_internet').tr(),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),

              const SizedBox(height: 12),

              // Simple Message
              Text(
                ('common.no_internet_connection').tr(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Colors.grey, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _checkStatusAfterVerification() async {
    if (_isCheckingStatus || _hasProcessedFromNotApproved) return;

    setState(() => _isCheckingStatus = true);

    try {
      // Force refresh and wait for completion
      ref.invalidate(currentUserProvider);
      final result = await ref.read(currentUserProvider.future);

      if (!mounted) {
        return;
      }

      if (result['success'] == true && result['data'] != null) {
        final userData = result['data'];
        final newStatus = userData['status']?.toString().toLowerCase();

        // Only redirect if status is definitely NOT approved
        final unapprovedStatuses = [
          'pending',
          'rejected',
          'unverified',
          'banned',
        ];
        if (unapprovedStatuses.contains(newStatus)) {
          if (mounted) {
            AppRouter.goHome(
              NotApprovedPage(
                status: newStatus ?? 'unknown',
                user: userData,
              ),
            );
            return;
          }
        } else {}
      } else if (result['error_key']?.toString() == AccountBanService.errorKey) {
        AccountBanService.show();
        return;
      } else {
        // Handle error case if needed
      }
    } catch (e) {
      // Don't redirect on error - stay in DeliveryHomePage
    } finally {
      if (mounted) {
        setState(() {
          _isCheckingStatus = false;
          _hasProcessedFromNotApproved = true;
        });
      }
    }
  }

  int? _readDeliveryManId(Map<String, dynamic> userData) {
    final cached = ref.read(currentDeliveryManIdProvider);
    if (cached != null) return cached;

    final userDataMap = userData['data'] as Map<String, dynamic>?;
    return DeliveryDriverIdResolver.fromUserData(userDataMap);
  }

  int? _resolveCurrentDeliveryManId() {
    final cached = ref.read(currentDeliveryManIdProvider);
    if (cached != null) return cached;

    final currentUser = ref.read(currentUserProvider).valueOrNull;
    final currentUserData = currentUser?['data'] as Map<String, dynamic>?;
    final fromCurrentUser = DeliveryDriverIdResolver.fromUserData(
      currentUserData,
    );
    if (fromCurrentUser != null) return fromCurrentUser;

    final deliveryState = ref.read(deliveryHomeStateProvider);
    final deliveryUserData =
        deliveryState.userData?['data'] as Map<String, dynamic>?;
    return DeliveryDriverIdResolver.fromUserData(deliveryUserData);
  }

  Future<void> _resumeTrackingForLatestAcceptedOrder() async {
    final deliveryManId = _resolveCurrentDeliveryManId();
    if (deliveryManId == null) return;

    var orders = ref.read(myOrdersProvider);
    if (orders.isEmpty) {
      final result = await ref.read(deliveryRepositoryProvider).getMyOrders();
      if (!mounted) return;
      if (result['success'] != true || result['data'] is! List<Order>) return;
      orders = (result['data'] as List<Order>)
          .where(
            (order) =>
                order.deliveryDriverId == null ||
                order.deliveryDriverId == deliveryManId,
          )
          .toList();
      ref.read(myOrdersProvider.notifier).state = orders;
    }

    final acceptedOrders =
        orders.where((order) => order.status == OrderStatus.accepted).toList()
          ..sort((a, b) {
            final aTime =
                a.acceptedDate ??
                a.createdAt ??
                DateTime.fromMillisecondsSinceEpoch(0);
            final bTime =
                b.acceptedDate ??
                b.createdAt ??
                DateTime.fromMillisecondsSinceEpoch(0);
            return bTime.compareTo(aTime);
          });

    if (acceptedOrders.isEmpty) return;

    if (!mounted) return;
    await DriverClientTrackingFlow.onDeliveryAction(
      context,
      ref: ref,
      orderId: acceptedOrders.first.id,
      driverId: deliveryManId,
      bypassDebounce: true,
    );
  }

  Future<void> _syncLocationPrivacyButton() async {
    final hidden = await DriverClientTrackingPauseState.isPausedByUser();
    if (!mounted) return;
    ref.read(driverHidesLocationProvider.notifier).state = hidden;
  }

  Future<void> _toggleLocationPrivacy() async {
    if (_locationPrivacyBusy) return;
    setState(() => _locationPrivacyBusy = true);
    try {
      final tracker = ref.read(trackingControllerProvider.notifier);
      final hidden = ref.read(driverHidesLocationProvider);
      if (!hidden) {
        await DriverClientTrackingPauseState.markPausedByUser();
        await tracker.pauseTrackingTemporarily(
          clearRemote: true,
          privacyReason: 'button',
        );
        ref.read(driverHidesLocationProvider.notifier).state = true;
        return;
      }

      await DriverClientTrackingPauseState.clearPausedByUser();
      ref.read(driverHidesLocationProvider.notifier).state = false;
      unawaited(DriverOpsReporter.showAgain());
      final resumed = await tracker.resumeActiveSession();
      if (!resumed && mounted) {
        await _resumeTrackingForLatestAcceptedOrder();
      }
    } finally {
      if (mounted) setState(() => _locationPrivacyBusy = false);
    }
  }

  Future<void> _toggleStatus() async {
    if (_isTogglingStatus) return;

    if (!_hasInternet) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.no_internet');
      }
      return;
    }

    int? userId;
    final userData = ref.read(currentUserProvider);

    if (userData.hasValue && userData.value != null) {
      final userDataMap = userData.value!['data'] as Map<String, dynamic>?;
      userId = userDataMap?['id'] as int?;
    }

    if (userId == null) {
      final deliveryState = ref.read(deliveryHomeStateProvider);

      if (deliveryState.userData != null) {
        final userDataMap =
            deliveryState.userData!['data'] as Map<String, dynamic>?;
        userId = userDataMap?['id'] as int?;
      }
    }

    if (userId == null) {
      if (mounted) {
        MessageHandler.showMessage(context, 'delivery.user_id_not_found');
      }
      return;
    }

    if (!mounted) return;
    setState(() => _isTogglingStatus = true);

    try {
      final repo = ref.read(deliveryRepositoryProvider);
      final result = await repo.toggleDeliveryManStatus(userId);

      if (result['success'] == true) {
        final isActive = result['data'] as bool? ?? false;

        // Update provider state
        ref.read(deliveryManStatusProvider.notifier).state = isActive
            ? DeliveryManStatus.online
            : DeliveryManStatus.offline;

        if (!isActive) {
          await ref
              .read(trackingControllerProvider.notifier)
              .pauseTrackingTemporarily(
                clearRemote: true,
                privacyReason: 'offline',
              );
        }

        // Force UI update
        if (mounted) {
          setState(() {});
        }

        // Show success message
        MessageHandler.showMessage(
          context,
          isActive ? 'delivery.success.now_online' : 'delivery.now_offline',
        );

        if (isActive) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            unawaited(_resumeTrackingForLatestAcceptedOrder());
          });
        }
      } else {
        final errorKey = ErrorMapper.extractMessageKey(result);
        MessageHandler.showMessage(
          context,
          errorKey ?? 'delivery.status_toggle_failed',
        );
      }
    } catch (e) {
      if (ErrorHandlerService.isTokenError(e)) {
        _navigateToTokenExpiredPage('delivery.session_expired_toggle_status');
        return;
      }

      if (mounted) {
        // Handle other errors
        if (e is DioException) {
          final errorKey = ErrorMapper.handleDioError(e);
          MessageHandler.showMessage(context, errorKey);
        } else {
          final errorKey = ErrorMapper.handleGenericError(e);
          MessageHandler.showMessage(context, errorKey);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isTogglingStatus = false);
      }
    }
  }

  void _navigateToTokenExpiredPage([String? customMessage]) {
    // Never kick the driver out — silent refresh + reload home state.
    // ignore: discarded_futures
    _recoverSessionQuietly();
  }

  Future<void> _recoverSessionQuietly() async {
    if (_hasHandledTokenNavigation) return;
    _hasHandledTokenNavigation = true;
    await TokenRefreshService.ensureFreshToken(force: true);
    if (!mounted) return;
    ref.read(deliveryHomeStateProvider.notifier).clearError();
    await ref.read(deliveryHomeStateProvider.notifier).refreshProfile();
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(currentUserProvider);
    final homeState = ref.watch(deliveryHomeStateProvider);

    // If we came from verification and still checking, show loading
    if (widget.fromNotApproved && _isCheckingStatus) {
      return _buildLoadingState();
    }

    // MODIFIED: Show No Internet Widget if no connection
    if (!_hasInternet) {
      return Scaffold(
        backgroundColor: greyBg,
        appBar: AppBar(
          title: Text(
            'delivery_home_page.delivery_partner'.tr(),
            style: const TextStyle(color: black, fontWeight: FontWeight.w700),
          ),
          backgroundColor: primaryYellow,
          foregroundColor: black,
          flexibleSpace: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [primaryYellow, accentYellow],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          iconTheme: const IconThemeData(color: black),
        ),
        body: _buildNoInternetWidget(),
      );
    }

    // For fresh data from verification, use it directly
    if (widget.fromNotApproved &&
        userAsync.hasValue &&
        userAsync.value != null &&
        userAsync.value!['success'] == true &&
        homeState.hasBootstrappedOrders &&
        homeState.userData != null) {
      return _buildMainContent(homeState.userData!, homeState);
    }

    // Normal flow for other cases
    return homeState.isLoading
        ? _buildLoadingState()
        : homeState.errorMessage != null
        ? _buildErrorState(homeState, context)
        : homeState.isLoggedIn && homeState.userData != null
        ? _buildMainContent(homeState.userData!, homeState)
        : const LoginPage();
  }

  Widget _buildMainContent(
    Map<String, dynamic> userData,
    DeliveryHomeState state,
  ) {
    final deliveryManId = _readDeliveryManId(userData);

    String? status;

    final userDataMap = userData['data'] as Map<String, dynamic>?;
    status = userDataMap?['status']?.toString().toLowerCase();

    // If we came from verification, trust the status we have
    if (widget.fromNotApproved) {
      if (status == 'approved') {
        // Continue to build the home page
      } else {
        final unapprovedStatuses = [
          'pending',
          'rejected',
          'unverified',
          'banned',
        ];
        if (unapprovedStatuses.contains(status)) {
          return NotApprovedPage(
            status: status ?? 'unknown',
            user: userDataMap ?? {},
          );
        }
      }
    } else {
      // Original logic for non-verification flows
      final unapprovedStatuses = [
        'pending',
        'rejected',
        'unverified',
        'banned',
      ];
      if (unapprovedStatuses.contains(status)) {
        return NotApprovedPage(
          status: status ?? 'unknown',
          user: userDataMap ?? {},
        );
      }
    }

    if (deliveryManId == null) {
      return _buildErrorState(
        DeliveryHomeState(errorMessage: 'Delivery profile not found'),
        context,
      );
    }

    final deliveryStatus = ref.watch(deliveryManStatusProvider);

    if (deliveryStatus == DeliveryManStatus.offline) {
      return _buildGlobalOfflineState();
    }

    return _buildOnlineState(deliveryStatus, deliveryManId);
  }

  bool get _barIsRtl => Directionality.of(context) == TextDirection.rtl;

  /// White pill on the right of the driver bar. Green GPS while the client
  /// can see the driver, red GPS-off while it is hidden. Same colors as the
  /// online switch.
  Widget _hideLocationButton(bool hidesLocation) {
    final sharing = !hidesLocation;
    final label = sharing
        ? 'delivery_home_page.hide_location'.tr()
        : 'delivery_home_page.show_location'.tr();
    final iconColor = sharing ? const Color(0xFF1B7F3A) : AppColors.primary;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _locationPrivacyBusy ? null : _toggleLocationPrivacy,
              child: SizedBox(
                width: 56,
                height: 36,
                child: Center(
                  child: _locationPrivacyBusy
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: iconColor,
                          ),
                        )
                      : Icon(
                          sharing ? Icons.gps_fixed : Icons.gps_off,
                          size: 20,
                          color: iconColor,
                          semanticLabel: label,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOnlineState(
    DeliveryManStatus deliveryStatus,
    int deliveryManId,
  ) {
    final hidesLocation = ref.watch(driverHidesLocationProvider);
    final hideOnRight = _barIsRtl ? _hideLocationButton(hidesLocation) : null;
    return Scaffold(
      backgroundColor: greyBg,
      extendBody: true,
      appBar: AppBar(
        title: Text(
          'delivery_home_page.delivery_partner'.tr(),
          style: const TextStyle(color: black, fontWeight: FontWeight.w700),
        ),
        backgroundColor: primaryYellow,
        foregroundColor: black,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryYellow, accentYellow],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        iconTheme: const IconThemeData(color: black),
        automaticallyImplyLeading: false,
        leading: hideOnRight,
        actions: [
          AppOnlineStatusToggle(
            isOnline: deliveryStatus == DeliveryManStatus.online,
            isLoading: _isTogglingStatus,
            onChanged: (_) => _toggleStatus(),
            onlineLabel: 'delivery_home_page.online'.tr(),
            offlineLabel: 'delivery_home_page.offline'.tr(),
            showLabel: false,
          ),
          if (!_barIsRtl) _hideLocationButton(hidesLocation),
        ],
      ),
      // extendBody lets the tabs paint under the glass so the page shows
      // on the left, right, and bottom. Scroll clearance lives on each list.
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: Builder(
        builder: (context) {
          context.locale;
          return ClientFloatingNavBar(
            currentIndex: _currentIndex,
            onTap: (index) {
              if (index == 2 && ref.read(myOrdersLoadRequestProvider) == 0) {
                ref.read(myOrdersLoadRequestProvider.notifier).state = 1;
              }
              if (mounted) {
                setState(() => _currentIndex = index);
              }
            },
            items: [
              ClientNavDestination(
                icon: Icons.list_alt,
                label: 'delivery_home_page.available'.tr(),
              ),
              ClientNavDestination(
                icon: Icons.chat_bubble_outline,
                label: 'service_requests.messages_title'.tr(),
              ),
              ClientNavDestination(
                icon: Icons.delivery_dining,
                label: 'delivery_home_page.my_orders'.tr(),
              ),
              ClientNavDestination(
                icon: Icons.person,
                label: 'delivery_home_page.profile'.tr(),
              ),
            ],
          );
        },
      ),
      // floatingActionButton: _buildStatusIndicator(deliveryStatus),
    );
  }

  Widget _buildLoadingState() {
    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        title: Text(
          'delivery_home_page.delivery_partner'.tr(),
          style: const TextStyle(color: black, fontWeight: FontWeight.w700),
        ),
        backgroundColor: primaryYellow,
        foregroundColor: black,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryYellow, accentYellow],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        iconTheme: const IconThemeData(color: black),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: primaryYellow),
            const SizedBox(height: 16),
            Text('delivery_home_page.loading_dashboard'.tr()),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(DeliveryHomeState state, BuildContext context) {
    final homeNotifier = ref.read(deliveryHomeStateProvider.notifier);

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        title: Text(
          'delivery_home_page.error_loading_profile'.tr(),
          style: const TextStyle(color: black, fontWeight: FontWeight.w700),
        ),
        backgroundColor: primaryYellow,
        foregroundColor: black,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [primaryYellow, accentYellow],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
        iconTheme: const IconThemeData(color: black),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 80, color: Colors.red),
              const SizedBox(height: 24),
              Text(
                'delivery_home_page.error_title'.tr(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                state.errorMessage ?? 'delivery_home_page.unknown_error'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: () => homeNotifier.refreshProfile(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                ),
                child: Text('common.retry'.tr()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGlobalOfflineState() {
    final hidesLocation = ref.watch(driverHidesLocationProvider);
    final hideOnRight = _barIsRtl ? _hideLocationButton(hidesLocation) : null;
    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppChrome.bar(
        title: Text('delivery_home_page.offline_title'.tr()),
        leading: hideOnRight,
        automaticallyImplyLeading: false,
        actions: [
          AppOnlineStatusToggle(
            isOnline: false,
            isLoading: _isTogglingStatus,
            onChanged: (_) => _toggleStatus(),
            showLabel: false,
          ),
          if (!_barIsRtl) _hideLocationButton(hidesLocation),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.offline_bolt, size: 100, color: Colors.grey),
              const SizedBox(height: 24),
              Text(
                'delivery_home_page.you_are_offline'.tr(),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'delivery_home_page.offline_description'.tr(),
                style: const TextStyle(
                  fontSize: 16,
                  color: Colors.grey,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isTogglingStatus ? null : _toggleStatus,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isTogglingStatus
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'delivery_home_page.go_online'.tr(),
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
