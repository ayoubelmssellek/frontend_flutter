import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/pages/auth/token_expired_page.dart';
import 'package:food_app/services/error_handler_service.dart';
import '../../providers/delivery_providers.dart';
import '../../providers/auth_providers.dart';
import 'available_orders_page.dart';
import 'my_orders_page.dart';
import 'delivery_profile_page.dart';
import 'not_approved_page.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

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

  const DeliveryHomeState({
    this.isLoading = true,
    this.isLoggedIn = false,
    this.userData,
    this.errorMessage,
    this.hasTokenError = false,
    this.hasSetInitialStatus = false,
  });

  DeliveryHomeState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    Map<String, dynamic>? userData,
    String? errorMessage,
    bool? hasTokenError,
    bool? hasSetInitialStatus,
  }) {
    return DeliveryHomeState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userData: userData ?? this.userData,
      errorMessage: errorMessage ?? this.errorMessage,
      hasTokenError: hasTokenError ?? this.hasTokenError,
      hasSetInitialStatus: hasSetInitialStatus ?? this.hasSetInitialStatus,
    );
  }
}

class DeliveryHomeStateNotifier extends StateNotifier<DeliveryHomeState> {
  final Ref ref;

  DeliveryHomeStateNotifier(this.ref) : super(const DeliveryHomeState()) {
    ref.listen<bool>(authStateProvider, (previous, next) {
      if (next == true) {
        _loadUserData();
      } else {
        state = state.copyWith(
          isLoggedIn: false,
          userData: null,
          isLoading: false,
          hasTokenError: false,
          hasSetInitialStatus: false,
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
        errorMessage: 'delivery_home_page.failed_to_check_auth'.tr(),
        hasTokenError: false,
      );
    }
  }

  Future<void> _loadUserData() async {
    try {
      state = state.copyWith(isLoading: true, hasTokenError: false);

      final result = await ref.read(currentUserProvider.future);

      if (result['success'] == true && result['data'] != null) {
        state = state.copyWith(
          userData: result,
          isLoading: false,
          errorMessage: null,
          isLoggedIn: true,
          hasTokenError: false,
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
            errorMessage: result['message'] ?? 'Failed to load user data',
            hasTokenError: false,
          );
        }
      }
    } catch (e) {
      print('❌ Error loading delivery user data: $e');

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
  bool _hasHandledTokenNavigation = false;
  bool _isCheckingStatus = false;
  bool _hasProcessedFromNotApproved = false;

  // MODIFIED: Simplified network service
  final DeliveryNetworkService _networkService = DeliveryNetworkService();
  StreamSubscription<bool>? _connectionSubscription;
  bool _hasInternet = true;

  final List<Widget> _pages = [
    const AvailableOrdersPage(),
    const MyOrdersPage(),
    const DeliveryProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;
    print(
      '🏠 DeliveryHomePage initialized - fromNotApproved: ${widget.fromNotApproved}',
    );

    _initConnectivity();

    if (widget.fromNotApproved) {
      _checkStatusAfterVerification();
    }
  }

  @override
  void dispose() {
    print('🏠 DeliveryHomePage disposed');
    _hasHandledTokenNavigation = false;
    _hasProcessedFromNotApproved = false;

    _connectionSubscription?.cancel();

    super.dispose();
  }

  // MODIFIED: Initialize connectivity monitoring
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

  // MODIFIED: Build No Internet Widget (simple)
  Widget _buildNoInternetWidget() {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Simple WiFi Off Icon
              Icon(Icons.wifi_off_rounded, size: 80, color: Colors.deepOrange),

              const SizedBox(height: 24),

              // Simple Title
              const Text(
                'No Internet Connection',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),

              const SizedBox(height: 12),

              // Simple Message
              const Text(
                'Please check your internet connection and try again.',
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
      print('🔄 Checking status after verification...');

      // Force refresh and wait for completion
      ref.invalidate(currentUserProvider);
      final result = await ref.read(currentUserProvider.future);

      if (!mounted) {
        print('❌ Widget not mounted after refresh - cancelling check');
        return;
      }

      print('🔄 Latest status after verification: ${result['success']}');

      if (result['success'] == true && result['data'] != null) {
        final userData = result['data'];
        final newStatus = userData['status']?.toString().toLowerCase();

        print('🔄 Latest user status: $newStatus');

        // Only redirect if status is definitely NOT approved
        final unapprovedStatuses = [
          'pending',
          'rejected',
          'unverified',
          'banned',
        ];
        if (unapprovedStatuses.contains(newStatus)) {
          print(
            '❌ Status is $newStatus after verification - redirecting to NotApprovedPage',
          );
          if (mounted) {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(
                builder: (_) => NotApprovedPage(
                  status: newStatus ?? 'unknown',
                  user: userData,
                ),
              ),
            );
            return;
          }
        } else {
          print(
            '🎉 Status check passed: $newStatus - staying in DeliveryHomePage',
          );
        }
      } else {
        print('⚠️ Could not verify status, but staying in DeliveryHomePage');
      }
    } catch (e) {
      print('❌ Error checking status after verification: $e');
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

  void _setInitialStatus(Map<String, dynamic> userData) {
    final state = ref.read(deliveryHomeStateProvider);
    if (state.hasSetInitialStatus) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        try {
          final userDataMap = userData['data'] as Map<String, dynamic>?;
          final deliveryDriver = userDataMap?['delivery_driver'] ?? {};
          final isActive = deliveryDriver['is_active'] == 1;

          print('🎯 Setting initial status - is_active: $isActive');

          ref.read(deliveryManStatusProvider.notifier).state = isActive
              ? DeliveryManStatus.online
              : DeliveryManStatus.offline;

          ref
              .read(deliveryHomeStateProvider.notifier)
              .setInitialStatusCompleted();

          print('🎯 Initial status set to: ${isActive ? 'Online' : 'Offline'}');
        } catch (e) {
          print('❌ Error setting initial status: $e');
        }
      }
    });
  }

  int? _getDeliveryManId(Map<String, dynamic> userData) {
    final userDataMap = userData['data'] as Map<String, dynamic>?;
    final deliveryDriverId = userDataMap?['delivery_driver_id'];

    if (deliveryDriverId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(currentDeliveryManIdProvider.notifier).state =
              deliveryDriverId;
        }
      });
      return deliveryDriverId;
    }
    return null;
  }

Future<void> _toggleStatus() async {
  if (_isTogglingStatus) return;
  
  print('🔄 ========== TOGGLE STATUS STARTED ==========');
  
  if (!_hasInternet) {
    if (mounted) {
      MessageHandler.showMessage(context, 'error.no_internet');
    }
    return;
  }

  int? userId;
  final userData = ref.read(currentUserProvider);
  
  print('🔍 currentUserProvider hasValue: ${userData.hasValue}');
  
  if (userData.hasValue && userData.value != null) {
    final userDataMap = userData.value!['data'] as Map<String, dynamic>?;
    userId = userDataMap?['id'] as int?;
    print('🔍 User ID from currentUserProvider: $userId');
  }

  if (userId == null) {
    final deliveryState = ref.read(deliveryHomeStateProvider);
    print('🔍 deliveryHomeStateProvider userData: ${deliveryState.userData != null}');
    
    if (deliveryState.userData != null) {
      final userDataMap = deliveryState.userData!['data'] as Map<String, dynamic>?;
      userId = userDataMap?['id'] as int?;
      print('🔍 User ID from deliveryHomeStateProvider: $userId');
    }
  }

  if (userId == null) {
    if (mounted) {
      MessageHandler.showMessage(context, 'delivery.user_id_not_found');
    }
    return;
  }

  print('🎯 Toggling status for user ID: $userId');
  
  if (!mounted) return;
  setState(() => _isTogglingStatus = true);

  try {
    final repo = ref.read(deliveryRepositoryProvider);
    print('📡 Calling toggleDeliveryManStatus API...');
    final result = await repo.toggleDeliveryManStatus(userId);

    print('📥 API Response: ${result.toString()}');
    
    if (result['success'] == true) {
      final isActive = result['data'] as bool? ?? false;
      
      print('✅ API Success! New isActive: $isActive');
      print('🎯 Old status: ${ref.read(deliveryManStatusProvider)}');
      
      // Update provider state
      ref.read(deliveryManStatusProvider.notifier).state = isActive
          ? DeliveryManStatus.online
          : DeliveryManStatus.offline;
      
      print('🎯 New status: ${ref.read(deliveryManStatusProvider)}');
      
      // Force UI update
      if (mounted) {
        setState(() {});
      }
      
      // Show success message
      MessageHandler.showMessage(
        context,
        isActive ? 'delivery.success.now_online' : 'delivery.now_offline',
      );

      print('✅ Status toggled successfully!');
    } else {
      final errorKey = ErrorMapper.extractMessageKey(result);
      print('❌ API Error: $errorKey');
      MessageHandler.showMessage(
        context,
        errorKey ?? 'delivery.status_toggle_failed',
      );
    }
  } catch (e) {
    print('❌ Error in _toggleStatus: $e');
    print('📚 Stack trace: ${e.toString()}');
    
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
    print('🔄 ========== TOGGLE STATUS COMPLETED ==========');
  }
}
  void _navigateToTokenExpiredPage([String? customMessage]) {
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => TokenExpiredPage(
            message:
                customMessage ??
                'delivery_home_page.session_expired_message'.tr(),
            allowGuestMode: false,
          ),
        ),
        (route) => false,
      );
    }
  }

  void _handleTokenErrors(DeliveryHomeState state, BuildContext context) {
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
    print('🏠 DeliveryHomePage building...');

    final userAsync = ref.watch(currentUserProvider);
    final homeState = ref.watch(deliveryHomeStateProvider);

    // Handle token errors first
    _handleTokenErrors(homeState, context);

    if (homeState.hasTokenError) {
      return const Scaffold(body: SizedBox.shrink());
    }

    // If we came from verification and still checking, show loading
    if (widget.fromNotApproved && _isCheckingStatus) {
      return _buildLoadingState();
    }

    // MODIFIED: Show No Internet Widget if no connection
    if (!_hasInternet) {
      return Scaffold(
        appBar: AppBar(
          title: Text('delivery_home_page.delivery_partner'.tr()),
          backgroundColor: Colors.deepOrange,
          foregroundColor: Colors.white,
        ),
        body: _buildNoInternetWidget(),
      );
    }

    // For fresh data from verification, use it directly
    if (widget.fromNotApproved &&
        userAsync.hasValue &&
        userAsync.value != null &&
        userAsync.value!['success'] == true) {
      final userData = userAsync.value!;
      print('🎯 Using fresh verified user data');
      return _buildMainContent(userData, homeState);
    }

    // Normal flow for other cases
    return homeState.isLoading
        ? _buildLoadingState()
        : homeState.errorMessage != null
        ? _buildErrorState(homeState, context)
        : homeState.isLoggedIn && homeState.userData != null
        ? _buildMainContent(homeState.userData!, homeState)
        : _buildTokenExpiredState();
  }

  Widget _buildMainContent(
    Map<String, dynamic> userData,
    DeliveryHomeState state,
  ) {
    // Set initial status if not set yet
    if (!state.hasSetInitialStatus) {
      _setInitialStatus(userData);
    }

    // Get delivery driver ID
    final deliveryManId = _getDeliveryManId(userData);

    String? status;

    final userDataMap = userData['data'] as Map<String, dynamic>?;
    status = userDataMap?['status']?.toString().toLowerCase();

    print('🔍 DeliveryHomePage - Final status: $status');

    // If we came from verification, trust the status we have
    if (widget.fromNotApproved) {
      print('🔍 From verification - trusting current status: $status');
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
          print('❌ Unapproved status from verified flow: $status');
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
        print(
          '🔍 User status is unapproved: $status - Redirecting to NotApprovedPage',
        );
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

  Widget _buildTokenExpiredState() {
    return TokenExpiredPage(
      message: 'Your session has expired. Please login again to continue.',
      allowGuestMode: false,
    );
  }

  Widget _buildOnlineState(
    DeliveryManStatus deliveryStatus,
    int deliveryManId,
  ) {
    print(
      '🎯 Building online state - Status: $deliveryStatus, DeliveryManId: $deliveryManId',
    );

    return Scaffold(
      appBar: AppBar(
        title: Text('delivery_home_page.delivery_partner'.tr()),
        backgroundColor: Colors.deepOrange,
        foregroundColor: Colors.white,
        actions: [
          _isTogglingStatus
              ? const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                )
              : Switch(
                  value: deliveryStatus == DeliveryManStatus.online,
                  onChanged: (value) => _toggleStatus(),
                  activeColor: Colors.green,
                ),
          const SizedBox(width: 16),
        ],
      ),
      body: IndexedStack(index: _currentIndex, children: _pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          if (mounted) {
            setState(() => _currentIndex = index);
          }
        },
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.list_alt),
            label: 'delivery_home_page.available'.tr(),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.delivery_dining),
            label: 'delivery_home_page.my_orders'.tr(),
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.person),
            label: 'delivery_home_page.profile'.tr(),
          ),
        ],
      ),
      // floatingActionButton: _buildStatusIndicator(deliveryStatus),
    );
  }

  Widget _buildLoadingState() {
    return Scaffold(
      appBar: AppBar(
        title: Text('delivery_home_page.delivery_partner'.tr()),
        backgroundColor: Colors.deepOrange,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('delivery_home_page.loading_profile'.tr()),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(DeliveryHomeState state, BuildContext context) {
    final homeNotifier = ref.read(deliveryHomeStateProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text('delivery_home_page.error_loading_profile'.tr()),
        backgroundColor: Colors.red,
        foregroundColor: Colors.white,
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
                  backgroundColor: Colors.deepOrange,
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
    print('🎯 Building global offline state');

    return Scaffold(
      appBar: AppBar(
        title: Text('delivery_home_page.offline_title'.tr()),
        backgroundColor: Colors.grey,
        foregroundColor: Colors.white,
        actions: [
          _isTogglingStatus
              ? const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  ),
                )
              : Switch(
                  value: false,
                  onChanged: (value) => _toggleStatus(),
                  activeColor: Colors.green,
                ),
          const SizedBox(width: 16),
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
                    backgroundColor: Colors.deepOrange,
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
