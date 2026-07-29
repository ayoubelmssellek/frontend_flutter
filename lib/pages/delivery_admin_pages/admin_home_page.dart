// Alternative version with better organization
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/models/order_model.dart';
import 'package:food_app/pages/auth/token_expired_page.dart';
import 'package:food_app/providers/delivery_providers.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/tracking_provider.dart';
import 'package:food_app/services/delivery/delivery_driver_id_resolver.dart';
import 'package:food_app/services/delivery/delivery_orders_bootstrap.dart';
import 'package:food_app/services/delivery/driver_client_tracking_flow.dart';
import 'package:food_app/services/error_handler_service.dart';
import 'package:food_app/services/analytics_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'pending_delivery_men_page.dart';
import 'approved_delivery_men_page.dart';
import 'admin_profile_page.dart';
import '../delivery/available_orders_page.dart';
import '../delivery/my_orders_page.dart';
import 'package:connectivity_plus/connectivity_plus.dart'; // ADD IMPORT
import 'business_owners_operational_fields_page.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_status_chrome.dart';

// ADD: Simple NetworkService for Admin Page
class AdminNetworkService {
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

// ✅ ADDED: Admin Home State Provider - Same pattern as DeliveryHomePage
final adminHomeStateProvider =
    StateNotifierProvider<AdminHomeStateNotifier, AdminHomeState>((ref) {
      return AdminHomeStateNotifier(ref);
    });

class AdminHomeState {
  final bool isLoading;
  final bool isLoggedIn;
  final Map<String, dynamic>? userData;
  final String? errorMessage;
  final bool hasTokenError;
  final bool hasSetInitialStatus;
  final bool hasBootstrappedOrders;

  const AdminHomeState({
    this.isLoading = true,
    this.isLoggedIn = false,
    this.userData,
    this.errorMessage,
    this.hasTokenError = false,
    this.hasSetInitialStatus = false,
    this.hasBootstrappedOrders = false,
  });

  AdminHomeState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    Map<String, dynamic>? userData,
    String? errorMessage,
    bool? hasTokenError,
    bool? hasSetInitialStatus,
    bool? hasBootstrappedOrders,
  }) {
    return AdminHomeState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userData: userData ?? this.userData,
      errorMessage: errorMessage ?? this.errorMessage,
      hasTokenError: hasTokenError ?? this.hasTokenError,
      hasSetInitialStatus: hasSetInitialStatus ?? this.hasSetInitialStatus,
      hasBootstrappedOrders:
          hasBootstrappedOrders ?? this.hasBootstrappedOrders,
    );
  }
}

class AdminHomeStateNotifier extends StateNotifier<AdminHomeState> {
  final Ref ref;

  AdminHomeStateNotifier(this.ref) : super(const AdminHomeState()) {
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
      final isLogged = ref.read(authStateProvider);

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
        errorMessage: 'admin_home_page.failed_to_check_auth'.tr(),
        hasTokenError: false,
      );
    }
  }

  Future<void> _loadUserData() async {
    try {
      state = state.copyWith(isLoading: true, hasTokenError: false);

      final result = await ref.read(authRepositoryProvider).getCurrentUser();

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
        final message = result['message'] ?? '';
        if (ErrorHandlerService.isTokenError(message)) {
          state = state.copyWith(
            isLoading: false,
            isLoggedIn: false,
            errorMessage: null,
            hasTokenError: true,
          );
        } else {
          state = state.copyWith(
            isLoading: false,
            isLoggedIn: false,
            errorMessage:
                result['message'] ??
                'admin_home_page.failed_load_user_data'.tr(),
            hasTokenError: false,
          );
        }
      }
    } catch (e) {
      if (ErrorHandlerService.isTokenError(e)) {
        state = state.copyWith(
          isLoading: false,
          isLoggedIn: false,
          errorMessage: null,
          hasTokenError: true,
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          isLoggedIn: false,
          errorMessage: ErrorHandlerService.getErrorMessage(e),
          hasTokenError: false,
        );
      }
    }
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

class AdminHomePage extends ConsumerStatefulWidget {
  const AdminHomePage({super.key});

  @override
  ConsumerState<AdminHomePage> createState() => _AdminHomePageState();
}

class _AdminHomePageState extends ConsumerState<AdminHomePage> {
  int _currentIndex = 1;
  bool _isTogglingStatus = false;
  bool _hasHandledTokenNavigation = false;

  // ADD: Network service and connectivity variables
  final AdminNetworkService _networkService = AdminNetworkService();
  StreamSubscription<bool>? _connectionSubscription;
  bool _hasInternet = true;

  // Use a getter so the pages are constructed at build-time (after
  // EasyLocalization is initialized). Constructing them as a field caused
  // `.tr()` to run too early and display raw keys like
  // "admin_home_page.pending" instead of the localized value.
  List<Widget> get _pages => [
    // Admin Management Section
    _AdminSectionWidget(),
    // Delivery Operations Section
    _DeliverySectionWidget(),
    // Profile Section
    const AdminProfilePage(),
  ];

  static Widget _AdminSectionWidget() {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: greyBg,
        body: Column(
          children: [
            Container(
              color: AppColors.canvas,
              child: TabBar(
                labelColor: AppColors.primary,
                unselectedLabelColor: AppColors.muted,
                indicatorColor: AppColors.primary,
                indicatorWeight: 2.5,
                tabs: [
                  Tab(
                    icon: const Icon(Icons.pending_actions),
                    text: 'admin_home_page.pending'.tr(),
                  ),
                  Tab(
                    icon: const Icon(Icons.verified_user),
                    text: 'admin_home_page.approved'.tr(),
                  ),
                  Tab(
                    icon: const Icon(Icons.store),
                    text: 'admin_home_page.businesses'.tr(),
                  ),
                ],
              ),
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  PendingDeliveryMenPage(),
                  ApprovedDeliveryMenPage(),
                  BusinessOwnersOperationalFieldsPage(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _DeliverySectionWidget() {
    return const _AdminDeliveryOrdersSection();
  }

  @override
  void initState() {
    super.initState();

    // ADD: Initialize connectivity
    _initConnectivity();
    AppAnalytics.setUserRole('admin');
  }

  @override
  void dispose() {
    _hasHandledTokenNavigation = false;

    // ADD: Cancel connectivity subscription
    _connectionSubscription?.cancel();

    super.dispose();
  }

  // ADD: Initialize connectivity monitoring
  Future<void> _initConnectivity() async {
    // Check initial connection
    _hasInternet = await _networkService.isConnected();

    // Listen for changes
    _connectionSubscription = _networkService.connectionStream.listen(
      (hasConnection) {
        if (!mounted) return;

        setState(() {
          _hasInternet = hasConnection;
        });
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

  // ADD: Build No Internet Widget (simple)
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
              Icon(
                Icons.wifi_off_rounded,
                size: 80,
                color: AppColors.primary,
              ),

              const SizedBox(height: 24),

              // Simple Title
              Text(
                'common.no_internet'.tr(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),

              const SizedBox(height: 12),

              // Simple Message
              Text(
                'common.check_internet_and_retry'.tr(),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Colors.grey, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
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

    final adminState = ref.read(adminHomeStateProvider);
    final adminUserData = adminState.userData?['data'] as Map<String, dynamic>?;
    return DeliveryDriverIdResolver.fromUserData(adminUserData);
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

  Future<void> _toggleStatus() async {
    if (_isTogglingStatus) return;

    // Check internet before toggling
    if (!_hasInternet) {
      if (mounted) {
        MessageHandler.showMessage(context, 'error.no_internet');
      }
      return;
    }

    // ✅ FIXED: Try both data sources to get user ID
    int? userId;

    // First try currentUserProvider
    final userData = ref.read(currentUserProvider);
    if (userData.hasValue && userData.value != null) {
      final userDataMap = userData.value!['data'] as Map<String, dynamic>?;
      userId = userDataMap?['id'] as int?;
    }

    // If not found, try adminHomeStateProvider
    if (userId == null) {
      final adminState = ref.read(adminHomeStateProvider);
      if (adminState.userData != null) {
        final userDataMap =
            adminState.userData!['data'] as Map<String, dynamic>?;
        userId = userDataMap?['id'] as int?;
      }
    }

    if (userId == null) {
      if (mounted) {
        MessageHandler.showMessage(
          context,
          'admin_home_page.user_profile_not_loaded',
        );
      }
      return;
    }

    if (!mounted) return;
    setState(() => _isTogglingStatus = true);

    try {
      final repo = ref.read(deliveryRepositoryProvider);
      // ✅ FIX: Now returns Map, not bool
      final result = await repo.toggleDeliveryManStatus(userId);

      if (result['success'] == true) {
        final isActive = result['data'] as bool? ?? false;

        ref.read(deliveryManStatusProvider.notifier).state = isActive
            ? DeliveryManStatus.online
            : DeliveryManStatus.offline;

        if (!isActive) {
          await ref
              .read(trackingControllerProvider.notifier)
              .pauseTrackingTemporarily(clearRemote: true);
        }

        // ✅ Use MessageHandler for success message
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
        // ✅ Use MessageHandler for error message from response
        MessageHandler.showMessageFromResponse(context, result);
      }
    } catch (e) {
      // Handle token errors
      if (ErrorHandlerService.isTokenError(e)) {
        _navigateToTokenExpiredPage('delivery.session_expired_toggle_status');
        return;
      }

      // ✅ Use ErrorMapper for other errors
      if (e is DioException) {
        final errorKey = ErrorMapper.handleDioError(e);
        MessageHandler.showMessage(context, errorKey);
      } else {
        final errorKey = ErrorMapper.handleGenericError(e);
        MessageHandler.showMessage(context, errorKey);
      }
    } finally {
      if (mounted) {
        setState(() => _isTogglingStatus = false);
      }
    }
  }

  // ✅ USE EXISTING TOKEN EXPIRED PAGE
  void _navigateToTokenExpiredPage([String? customMessage]) {
    if (_hasHandledTokenNavigation || !mounted) return;

    _hasHandledTokenNavigation = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => TokenExpiredPage(
            message: customMessage ?? 'common.session_expired_message'.tr(),
            allowGuestMode: false,
          ),
        ),
        (route) => false,
      );
    });
  }

  // Handle token errors
  void _handleTokenErrors(AdminHomeState state, BuildContext context) {
    if (_hasHandledTokenNavigation || !mounted) return;

    if (state.hasTokenError) {
      _hasHandledTokenNavigation = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _navigateToTokenExpiredPage();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final adminState = ref.watch(adminHomeStateProvider);
    final deliveryStatus = ref.watch(deliveryManStatusProvider);

    // ✅ FIXED: Simplified approach - only use adminHomeStateProvider
    // This prevents the infinite loop from currentUserProvider updates

    // Handle token errors
    _handleTokenErrors(adminState, context);

    // For token errors, return empty container (navigation will handle it)
    if (adminState.hasTokenError) {
      return const Scaffold(body: SizedBox.shrink());
    }

    // Show No Internet Screen if no connection
    if (!_hasInternet) {
      return Scaffold(
        backgroundColor: greyBg,
        appBar: AppBar(
          title: Text(
            'admin_home_page.admin_panel'.tr(),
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
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentIndex,
          selectedItemColor: secondaryRed,
          unselectedItemColor: greyText,
          backgroundColor: white,
          type: BottomNavigationBarType.fixed,
          onTap: (index) {
            if (mounted) {
              setState(() => _currentIndex = index);
            }
          },
          items: [
            BottomNavigationBarItem(
              icon: const Icon(Icons.admin_panel_settings),
              label: 'admin_home_page.admin'.tr(),
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.delivery_dining),
              label: 'admin_home_page.delivery'.tr(),
            ),
            BottomNavigationBarItem(
              icon: const Icon(Icons.person),
              label: 'admin_home_page.profile'.tr(),
            ),
          ],
        ),
      );
    }

    return adminState.isLoading
        ? _buildLoadingState()
        : adminState.errorMessage != null
        ? _buildErrorState(adminState, context)
        : adminState.isLoggedIn && adminState.userData != null
        ? _buildMainContent(adminState.userData!, adminState, deliveryStatus)
        : _buildTokenExpiredState();
  }

  Widget _buildMainContent(
    Map<String, dynamic> userData,
    AdminHomeState state,
    DeliveryManStatus deliveryStatus,
  ) {
    // Check if admin is offline and show offline page
    if (deliveryStatus == DeliveryManStatus.offline) {
      return _buildGlobalOfflineState();
    }

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        title: Text(
          _getAppBarTitle(_currentIndex),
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
        actions: [
          AppOnlineStatusToggle(
            isOnline: deliveryStatus == DeliveryManStatus.online,
            isLoading: _isTogglingStatus,
            onChanged: (_) => _toggleStatus(),
            onlineLabel: 'admin_home_page.online'.tr(),
            offlineLabel: 'admin_home_page.offline'.tr(),
          ),
        ],
      ),
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        selectedItemColor: secondaryRed,
        unselectedItemColor: greyText,
        backgroundColor: white,
        type: BottomNavigationBarType.fixed,
        onTap: (index) {
          if (mounted) {
            setState(() => _currentIndex = index);
          }
        },
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.admin_panel_settings),
            label: 'admin_home_page.admin'.tr(),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.delivery_dining),
            label: 'admin_home_page.delivery'.tr(),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.person),
            label: 'admin_home_page.profile'.tr(),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState() {
    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        title: Text(
          'admin_home_page.admin_panel'.tr(),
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
            Text('admin_home_page.loading_dashboard'.tr()),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(AdminHomeState state, BuildContext context) {
    final adminNotifier = ref.read(adminHomeStateProvider.notifier);

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppBar(
        title: Text(
          'admin_home_page.admin_panel_error'.tr(),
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
                'admin_home_page.error_loading_profile'.tr(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                state.errorMessage ??
                    'admin_home_page.error_loading_profile'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 16, color: Colors.grey),
              ),
              const SizedBox(height: 32),
              ElevatedButton(
                onPressed: () => adminNotifier.refreshProfile(),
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

  Widget _buildTokenExpiredState() {
    return TokenExpiredPage(
      message: 'common.session_expired_message'.tr(),
      allowGuestMode: false,
    );
  }

  // ✅ ADDED: Build Global Offline State - Similar to DeliveryHomePage
  Widget _buildGlobalOfflineState() {
    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppChrome.bar(
        title: Text('admin_home_page.offline_title'.tr()),
        actions: [
          AppOnlineStatusToggle(
            isOnline: false,
            isLoading: _isTogglingStatus,
            onChanged: (_) => _toggleStatus(),
            showLabel: false,
          ),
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
                'admin_home_page.you_are_offline'.tr(),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'admin_home_page.offline_description'.tr(),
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
                          'admin_home_page.go_online'.tr(),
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

  String _getAppBarTitle(int index) {
    switch (index) {
      case 0:
        return 'admin_home_page.admin_management'.tr();
      case 1:
        return 'admin_home_page.delivery_operations'.tr();
      case 2:
        return 'admin_home_page.admin_profile'.tr();
      default:
        return 'admin_home_page.admin_panel'.tr();
    }
  }
}

/// Lazy-loads [MyOrdersPage] when the admin opens the My orders sub-tab.
class _AdminDeliveryOrdersSection extends ConsumerStatefulWidget {
  const _AdminDeliveryOrdersSection();

  @override
  ConsumerState<_AdminDeliveryOrdersSection> createState() =>
      _AdminDeliveryOrdersSectionState();
}

class _AdminDeliveryOrdersSectionState
    extends ConsumerState<_AdminDeliveryOrdersSection>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    if (_tabController.index == 1 &&
        ref.read(myOrdersLoadRequestProvider) == 0) {
      ref.read(myOrdersLoadRequestProvider.notifier).state = 1;
    }
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: greyBg,
      body: Column(
        children: [
          Container(
            color: AppColors.canvas,
            child: TabBar(
              controller: _tabController,
              labelColor: AppColors.primary,
              unselectedLabelColor: AppColors.muted,
              indicatorColor: AppColors.primary,
              indicatorWeight: 2.5,
              tabs: [
                Tab(
                  icon: const Icon(Icons.pending_actions),
                  text: 'admin_home_page.available'.tr(),
                ),
                Tab(
                  icon: const Icon(Icons.list_alt),
                  text: 'admin_home_page.my_orders'.tr(),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [AvailableOrdersPage(), MyOrdersPage()],
            ),
          ),
        ],
      ),
    );
  }
}
