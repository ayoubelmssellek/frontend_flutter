// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/pages/home/promotional_banners.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/pages/auth/token_expired_page.dart';
import 'package:food_app/pages/cart/cart_checkout_nav.dart';
import 'package:food_app/pages/home/favorites_page.dart';
import 'package:food_app/pages/home/profile_page/client_profile_page.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/pages/service_requests/client_service_requests_page.dart';
// import 'package:food_app/pages/home/store_suggestion_bottom_sheet.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/favorites_provider.dart';
import 'package:food_app/providers/promotional_banners_provider/promotional_banners_providers.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/rating_providers.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/chat_outbox_sync.dart';
import 'package:food_app/services/error_handler_service.dart';
import 'package:food_app/services/analytics_service.dart';
import 'package:food_app/widgets/home_page/business_types.dart';
import 'package:food_app/widgets/home_page/custom_app_bar.dart';
import 'package:food_app/widgets/home_page/orders_section.dart';
import 'package:food_app/widgets/home_page/rating_section.dart';
import 'package:food_app/widgets/home_page/service_request_home_banner.dart';
// import 'package:food_app/reel_system/widgets/reels_home_section.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:food_app/theme/app_colors.dart';


// NetworkService class
class NetworkService {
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

// final storeSuggestionDismissedProvider = FutureProvider<bool>((ref) async {
//   final prefs = await SharedPreferences.getInstance();
//   return prefs.getBool('store_suggestion_dismissed') ?? false;
// });

// Future<void> saveStoreSuggestionDismissed(bool dismissed) async {
//   final prefs = await SharedPreferences.getInstance();
//   await prefs.setBool('store_suggestion_dismissed', dismissed);
// }

final clientHomeStateProvider =
    StateNotifierProvider<ClientHomeStateNotifier, ClientHomeState>((ref) {
      return ClientHomeStateNotifier(ref);
    });

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    if (translation.isEmpty ||
        translation == key ||
        translation.startsWith('home_page.')) {
      return fallback;
    }
    return translation;
  } catch (e) {
    return fallback;
  }
}

class ClientHomeState {
  final bool isLoading;
  final bool isLoggedIn;
  final Map<String, dynamic>? userData;
  final String? errorMessage;
  final bool hasTokenError;
  final bool hasSetInitialStatus;

  const ClientHomeState({
    this.isLoading = true,
    this.isLoggedIn = false,
    this.userData,
    this.errorMessage,
    this.hasTokenError = false,
    this.hasSetInitialStatus = false,
  });

  ClientHomeState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    Map<String, dynamic>? userData,
    String? errorMessage,
    bool? hasTokenError,
    bool? hasSetInitialStatus,
  }) {
    return ClientHomeState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userData: userData ?? this.userData,
      errorMessage: errorMessage ?? this.errorMessage,
      hasTokenError: hasTokenError ?? this.hasTokenError,
      hasSetInitialStatus: hasSetInitialStatus ?? this.hasSetInitialStatus,
    );
  }
}

class ClientHomeStateNotifier extends StateNotifier<ClientHomeState> {
  final Ref ref;

  ClientHomeStateNotifier(this.ref) : super(const ClientHomeState()) {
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
      var isLogged = ref.read(authStateProvider);

      // Recover if home opened before appStart flipped authState.
      if (!isLogged) {
        final hasToken = await SecureStorage.isLoggedIn();
        if (hasToken) {
          isLogged = true;
          ref.read(authStateProvider.notifier).state = true;
        }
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
        errorMessage: _tr(
          'home_page.failed_to_check_auth_status',
          'Failed to check authentication status.',
        ),
        hasTokenError: false,
      );
    }
  }

  Future<void> _loadUserData() async {
    try {
      state = state.copyWith(isLoading: true, hasTokenError: false);

        final result = await ref
          .read(authRepositoryProvider)
          .getCurrentUser(caller: 'clientHomeStateNotifier._loadUserData');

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
            errorMessage:
                result['message'] ??
                _tr(
                  'profile_page.failed_to_load_user_data',
                  'Failed to load user data',
                ),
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

  int? getClientId() {
    if (state.userData != null) {
      final userDataMap = state.userData!['data'] as Map<String, dynamic>?;
      final clientId = userDataMap?['client_id'];
      return clientId is int ? clientId : null;
    }
    return null;
  }

  int? getUserId() {
    if (state.userData != null) {
      final userDataMap = state.userData!['data'] as Map<String, dynamic>?;
      final userId = userDataMap?['id'];
      return userId is int ? userId : null;
    }
    return null;
  }
}

class ClientHomePage extends ConsumerStatefulWidget {
  final int initialTab;

  const ClientHomePage({super.key, this.initialTab = 0});

  @override
  ConsumerState<ClientHomePage> createState() => _ClientHomePageState();
}

class _ClientHomePageState extends ConsumerState<ClientHomePage> {
  late int _currentIndex;
  String _selectedBusinessType = 'Restaurant';
  bool _isRefreshing = false;
  bool _hasHandledTokenNavigation = false;
  bool _mounted = true;
  bool _showOrdersSection = false;
  bool _showBannersSection = false;
  bool _isPrimingHomeSections = false;
  bool _ordersLoadInFlight = false;
  int? _lastLoadedOrdersClientId;
  // bool _showSuggestionBar = false;
  // bool _isCheckingStorage = true;
  // Timer? _suggestionTimer;

  final NetworkService _networkService = NetworkService();
  StreamSubscription<bool>? _connectionSubscription;
  bool _hasInternet = true;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialTab;

    _initConnectivity();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppAnalytics.setUserRole('client');
      AppAnalytics.logScreenView('client_home');
      ref.read(clientHomeStateProvider.notifier).clearError();

      _primeHomeSections();
      if (widget.initialTab != 0) {
        _handleTabNavigation(widget.initialTab);
      }

      // _initializeStoreSuggestion();
    });
  }

  Future<void> _primeHomeSections() async {
    if (!_mounted || _isPrimingHomeSections) return;
    _isPrimingHomeSections = true;

    // Ensure splash auth bootstrap finished (token → authState).
    try {
      await ref.read(appStartProvider.future);
    } catch (_) {}

    // Big-app pattern: mount sections immediately (skeletons), load feed in parallel.
    final isLoggedIn = ref.read(authStateProvider);
    if (_mounted) {
      setState(() {
        _showOrdersSection = isLoggedIn;
        _showBannersSection = true;
      });
    }
    if (isLoggedIn) {
      unawaited(_ensureActiveOrdersLoaded(caller: 'prime'));
      _ensureChatSourcesLoaded();
    }

    try {
      final lang = context.locale.languageCode;

      final results = await Future.wait([
        ref.read(businessTypesProvider.future),
        ref.read(promotionalBannersProvider(lang).future),
      ]);

      if (!_mounted) return;

      final businessTypesResult = results[0] as Map<String, dynamic>;
      if ((businessTypesResult['cache_stale'] ?? false) == true) {
        unawaited(refreshBusinessTypesInBackground(ref));
      }

      final bannersResult = results[1] as Map<String, dynamic>;
      if ((bannersResult['cache_stale'] ?? false) == true) {
        unawaited(refreshPromotionalBanners(ref, languageCode: lang));
      }
    } catch (_) {
      // Sections already mounted; providers surface their own loading/error UI.
    } finally {
      _isPrimingHomeSections = false;
    }
  }

  /// Wait for client id (user profile), then fetch active orders.
  /// Replaces the old fixed 2s delay that often raced and missed first paint.
  Future<void> _ensureActiveOrdersLoaded({required String caller}) async {
    if (!_mounted || _ordersLoadInFlight) return;

    final isLoggedIn = ref.read(authStateProvider);
    if (!isLoggedIn) return;

    if (_mounted && !_showOrdersSection) {
      setState(() => _showOrdersSection = true);
    }

    _ordersLoadInFlight = true;
    try {
      var clientId = _getClientId();

      if (clientId == 0) {
        try {
          await ref.read(currentUserProvider.future);
        } catch (_) {}
        clientId = _getClientId();
      }

      if (clientId == 0) {
        final homeState = ref.read(clientHomeStateProvider);
        if (homeState.isLoading || homeState.userData == null) {
          try {
            await ref.read(clientHomeStateProvider.notifier).refreshProfile();
          } catch (_) {}
          clientId = _getClientId();
        }
      }

      // Short poll while profile is still resolving (no fixed 2s miss).
      for (var i = 0; i < 20 && clientId == 0 && _mounted; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
        clientId = _getClientId();
      }

      if (!_mounted || clientId == 0) return;

      // Load once per client on first open; pull-to-refresh always reloads.
      if (caller != 'refresh' && _lastLoadedOrdersClientId == clientId) {
        return;
      }

      await ref.read(activeClientOrdersProvider.notifier).refreshActiveClientOrders(
            clientId,
            caller: 'ClientHome._ensureActiveOrdersLoaded.$caller',
          );
      _lastLoadedOrdersClientId = clientId;
    } finally {
      _ordersLoadInFlight = false;
    }
  }

  @override
  void dispose() {
    _mounted = false;
    _hasHandledTokenNavigation = false;
    // _suggestionTimer?.cancel();
    _connectionSubscription?.cancel();
    super.dispose();
  }

  Future<void> _initConnectivity() async {
    _hasInternet = await _networkService.isConnected();
    unawaited(ChatOutboxSync.instance.start());

    _connectionSubscription = _networkService.connectionStream.listen(
      (hasConnection) {
        if (!_mounted) return;

        setState(() {
          _hasInternet = hasConnection;
        });
        if (hasConnection) {
          unawaited(ChatOutboxSync.instance.flushAll());
        }
      },
      onError: (error) {
        if (_mounted) {
          setState(() {
            _hasInternet = false;
          });
        }
      },
    );
  }

  // Future<void> _initializeStoreSuggestion() async {
  //   if (!_mounted) return;

  //   setState(() {
  //     _isCheckingStorage = true;
  //   });

  //   try {
  //     final shouldShow = await _shouldShowStoreSuggestion();

  //     if (shouldShow && mounted) {
  //       _suggestionTimer = Timer(const Duration(seconds: 40), () {
  //         if (mounted) {
  //           setState(() {
  //             _showSuggestionBar = true;
  //           });
  //         }
  //       });
  //     }
  //   } catch (e) {
  //     // Handle error silently
  //   } finally {
  //     if (_mounted) {
  //       setState(() {
  //         _isCheckingStorage = false;
  //       });
  //     }
  //   }
  // }

  // Future<bool> _shouldShowStoreSuggestion() async {
  //   final prefs = await SharedPreferences.getInstance();
  //   final lastShownDate = prefs.getString('store_suggestion_last_shown');

  //   if (lastShownDate == null) {
  //     return true;
  //   }

  //   final lastDate = DateTime.parse(lastShownDate);
  //   final now = DateTime.now();

  //   return now.difference(lastDate).inDays >= 1;
  // }

  void _loadOrdersOnStartup() {
    unawaited(_ensureActiveOrdersLoaded(caller: 'startup'));
  }

  // void _showStoreSuggestionSheet() async {
  //   if (!_mounted) return;

  //   final prefs = await SharedPreferences.getInstance();
  //   final now = DateTime.now();
  //   await prefs.setString('store_suggestion_last_shown', now.toIso8601String());

  //   showModalBottomSheet(
  //     context: context,
  //     isScrollControlled: true,
  //     backgroundColor: Colors.transparent,
  //     builder: (context) => StoreSuggestionBottomSheet(
  //       onSuggestStore: _handleStoreSuggestion,
  //       onDismiss: _handleDismissStoreSuggestion,
  //     ),
  //   );
  // }

  // Future<void> _handleStoreSuggestion(String storeName) async {
  //   try {
  //     final result = await ref.read(
  //       storeClientSubmissionProvider(storeName).future,
  //     );

  //     if (result['success'] == true) {
  //       await saveStoreSuggestionDismissed(true);

  //       if (_mounted) {
  //         setState(() {
  //           _showSuggestionBar = false;
  //         });
  //       }

  //       MessageHandler.showMessageFromResponse(context, result);
  //     } else {
  //       MessageHandler.showMessageFromResponse(context, result);
  //     }
  //   } catch (e) {
  //     if (e is DioException) {
  //       final errorKey = ErrorMapper.handleDioError(e);
  //       MessageHandler.showMessage(context, errorKey);
  //     } else {
  //       final errorKey = ErrorMapper.handleGenericError(e);
  //       MessageHandler.showMessage(context, errorKey);
  //     }
  //   }
  // }

  // Future<void> _handleDismissStoreSuggestion() async {
  //   await saveStoreSuggestionDismissed(true);

  //   if (_mounted) {
  //     setState(() {
  //       _showSuggestionBar = false;
  //     });
  //   }

  //   if (_mounted) {
  //     MessageHandler.showMessage(context, 'store_suggestion.dismissed_message');
  //   }
  // }

  int _getClientId() {
    if (!_mounted) return 0;

    final userData = ref.read(currentUserProvider);
    if (userData.hasValue && userData.value != null) {
      final userDataMap = userData.value!['data'] as Map<String, dynamic>?;
      final fromClient = _parsePositiveInt(userDataMap?['client_id']);
      if (fromClient != 0) return fromClient;
    }

    final clientState = ref.read(clientHomeStateProvider);
    if (clientState.userData != null) {
      final userDataMap =
          clientState.userData!['data'] as Map<String, dynamic>?;
      final fromClient = _parsePositiveInt(userDataMap?['client_id']);
      if (fromClient != 0) return fromClient;
    }

    if (userData.hasValue && userData.value != null) {
      final userDataMap = userData.value!['data'] as Map<String, dynamic>?;
      final fromUser = _parsePositiveInt(userDataMap?['id']);
      if (fromUser != 0) return fromUser;
    }

    return 0;
  }

  int _parsePositiveInt(dynamic value) {
    if (value is int) return value > 0 ? value : 0;
    if (value is num) {
      final asInt = value.toInt();
      return asInt > 0 ? asInt : 0;
    }
    if (value is String) {
      final asInt = int.tryParse(value.trim());
      return (asInt != null && asInt > 0) ? asInt : 0;
    }
    return 0;
  }

  @override
  void didUpdateWidget(ClientHomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      setState(() {
        _currentIndex = widget.initialTab;
      });
      _handleTabNavigation(widget.initialTab);
    }
  }

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;

    if (!_hasInternet) {
      if (_mounted) {
        MessageHandler.showMessage(context, 'error.no_internet');
      }
      return;
    }

    setState(() => _isRefreshing = true);

    try {
      final refreshOperations = <Future>[];

      refreshOperations.add(ref.refresh(currentUserProvider.future));

      refreshOperations.add(
        ref.read(clientHomeStateProvider.notifier).refreshProfile(),
      );

      await Future.wait(refreshOperations);

      if (_mounted) {
        await _ensureActiveOrdersLoaded(caller: 'refresh');
      }

      if (_mounted) {
        await Future.wait([
          refreshBusinessTypesInBackground(ref),
          refreshPromotionalBanners(
            ref,
            languageCode: context.locale.languageCode,
          ),
        ]);
      }

      if (_mounted) {
        refreshRatingSection(ref);
      }

      await Future.delayed(const Duration(milliseconds: 500));
    } catch (e) {
      if (_mounted) {
        if (e is DioException) {
          final errorKey = ErrorMapper.handleDioError(e);
          MessageHandler.showMessage(context, errorKey);
        } else {
          final errorKey = ErrorMapper.handleGenericError(e);
          MessageHandler.showMessage(context, errorKey);
        }
      }
    } finally {
      if (_mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  void _handleTokenErrors(ClientHomeState state, BuildContext context) {
    if (_hasHandledTokenNavigation || !_mounted) return;

    if (state.hasTokenError) {
      _hasHandledTokenNavigation = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_mounted) {
          _navigateToTokenExpiredPage();
        }
      });
    }
  }

  void _navigateToTokenExpiredPage([String? customMessage]) {
    if (_mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => TokenExpiredPage(
            message:
                customMessage ??
                _tr(
                  "home_page.token_expired",
                  "Your session has expired. Please log in again.",
                ),
            allowGuestMode: true,
          ),
        ),
        (route) => false,
      );
    }
  }

  void _navigateToChats() {
    final isLoggedIn = ref.read(authStateProvider);
    if (!isLoggedIn) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ClientServiceRequestsPage()),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  bool get _hasActiveChats {
    // Guests must not get a Chats tab from leftover disk cache — it breaks
    // bottom-nav indexing and taps feel dead / wrong.
    if (!ref.watch(authStateProvider)) return false;
    final orders =
        ref.watch(clientOrdersProvider).valueOrNull?.orders ?? const [];
    if (orders.any(ChatInboxRules.clientOrderInInbox)) return true;
    final reqs = ref.watch(clientServiceRequestsProvider);
    return reqs.any(ChatInboxRules.serviceRequestInInbox);
  }

  void _ensureChatSourcesLoaded() {
    final isLoggedIn = ref.read(authStateProvider);
    if (!isLoggedIn) return;
    unawaited(ref.read(clientServiceRequestsProvider.notifier).load());
    final clientId = ref.read(clientIdProvider);
    if (clientId != 0) {
      unawaited(
        ref
            .read(clientOrdersProvider.notifier)
            .refreshClientOrders(clientId, caller: 'homeChatsTab'),
      );
    }
  }

  void _handleTabNavigation(int visualIndex) {
    if (!_hasInternet && _mounted) {
      MessageHandler.showMessage(context, 'error.no_internet');
      return;
    }

    final showChats = _hasActiveChats;
    // Visual without chats: 0 home, 1 favorites, 2 cart, 3 you
    // Visual with chats: 0 home, 1 chats, 2 favorites, 3 cart, 4 you
    final int logical;
    if (showChats) {
      logical = visualIndex;
    } else {
      logical = visualIndex == 0 ? 0 : visualIndex + 1;
    }

    switch (logical) {
      case 0:
        setState(() => _currentIndex = 0);
        break;
      case 1:
        _navigateToChats();
        break;
      case 2:
        _navigateToFavorites();
        break;
      case 3:
        _navigateToCheckout();
        break;
      case 4:
        _navigateToProfile();
        break;
    }
  }

  int _visualBottomIndex(bool showChats) {
    if (showChats) return _currentIndex.clamp(0, 4);
    // Logical: 0 home, 1 chats, 2 fav, 3 cart, 4 you → visual without chats
    if (_currentIndex <= 0) return 0;
    if (_currentIndex == 1) return 0; // chats gone → highlight home
    return (_currentIndex - 1).clamp(0, 3);
  }

  BottomNavigationBarItem _navItem({
    required int logicalIndex,
    required int visualSelected,
    required bool showChats,
    required IconData icon,
    required String label,
  }) {
    final visualIndex = showChats
        ? logicalIndex
        : (logicalIndex == 0 ? 0 : logicalIndex - 1);
    final selected = visualSelected == visualIndex;
    return BottomNavigationBarItem(
      icon: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? secondaryRed.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          icon,
          size: 22,
          color: selected ? secondaryRed : greyText,
        ),
      ),
      label: label,
    );
  }

  String _navLabel(String key, String fallback) {
    // Prefer nested/flat home_page.* keys.
    final nested = 'home_page.$key';
    try {
      final t = nested.tr();
      if (t.isNotEmpty && t != nested && !t.startsWith('home_page.')) {
        return t;
      }
    } catch (_) {}
    return fallback;
  }

  void _navigateToProfile() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfilePage()),
    );
  }

  void _navigateToFavorites() {
    final loggedIn = ref.read(authStateProvider);
    if (!loggedIn) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginPage()),
      );
      return;
    }
    unawaited(ref.read(favoritesProvider.notifier).refresh());
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const FavoritesPage()),
    );
  }

  void _navigateToCheckout() {
    openCartCheckoutOrWeighableRequest(context, ref);
  }

  Widget _buildNoInternetWidget() {
    return Scaffold(
      backgroundColor: greyBg,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off_rounded, size: 80, color: secondaryRed),
              const SizedBox(height: 24),
              Text(
                'common.no_internet_connection'.tr(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'common.connect_to_internet_message'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  color: greyText,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final clientHomeState = ref.watch(clientHomeStateProvider);
    // final storeSuggestionDismissedAsync = ref.watch(
    //   storeSuggestionDismissedProvider,
    // );

    ref.listen<bool>(authStateProvider, (previous, next) {
      if (!_mounted) return;
      if (next == true) {
        if (!_showOrdersSection) {
          setState(() => _showOrdersSection = true);
        }
        unawaited(_ensureActiveOrdersLoaded(caller: 'authListen'));
      } else if (_showOrdersSection) {
        setState(() => _showOrdersSection = false);
        _lastLoadedOrdersClientId = null;
        ref.read(activeClientOrdersProvider.notifier).clearOrders();
      }
    });

    ref.listen<ClientHomeState>(clientHomeStateProvider, (previous, next) {
      if (!_mounted) return;
      final becameReady = next.isLoggedIn &&
          next.userData != null &&
          (previous?.userData == null || previous?.isLoggedIn != true);
      if (becameReady) {
        if (!_showOrdersSection) {
          setState(() => _showOrdersSection = true);
        }
        unawaited(_ensureActiveOrdersLoaded(caller: 'homeStateListen'));
      }
    });

    _handleTokenErrors(clientHomeState, context);

    // Never leave guests on a blank scaffold with no bottom nav while
    // token-expired navigation is scheduled.
    if (clientHomeState.hasTokenError) {
      return Scaffold(
        backgroundColor: greyBg,
        body: const Center(child: CircularProgressIndicator()),
        bottomNavigationBar: _buildBottomNavBar(),
      );
    }

    if (!_hasInternet) {
      return Scaffold(
        backgroundColor: greyBg,
        body: _buildNoInternetWidget(),
        bottomNavigationBar: _buildBottomNavBar(),
      );
    }

    return Scaffold(
      key: ValueKey(context.locale),
      backgroundColor: greyBg,
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _handleRefresh,
            color: primaryYellow,
            backgroundColor: greyBg,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [primaryYellow, accentYellow],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(24),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: black.withOpacity(0.1),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        const LocationAppBar(),
                        if (_hasInternet)
                          Column(
                            children: [
                              const SizedBox(height: 16),
                              BusinessTypesSection(
                                selectedBusinessType: _selectedBusinessType,
                                onBusinessTypeSelected: (businessType) {
                                  setState(
                                    () => _selectedBusinessType = businessType,
                                  );
                                },
                              ),
                              const SizedBox(height: 24),
                            ],
                          )
                        else
                          const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),

                SliverToBoxAdapter(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: greyBg,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Column(
                        children: [
                          if (_hasInternet) ...[
                            const RatingSection(),
                            const SizedBox(height: 16),
                            const ServiceRequestHomeBanner(),
                            if (_showOrdersSection) const OrdersSection(),
                            if (_showOrdersSection) const SizedBox(height: 10),
                            if (_showBannersSection) const PromotionalBannersSection(),
                            // const ReelsHomeSection(),
                            if (_showBannersSection) const SizedBox(height: 10),
                            const SizedBox(height: 32),
                          ] else ...[
                            const SizedBox(height: 100),
                            Center(
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.wifi_off_rounded,
                                    size: 60,
                                    color: greyText,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    _tr(
                                      'home_page.connect_to_see_content',
                                      'Connect to internet to see content',
                                    ),
                                    style: TextStyle(color: greyText),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 32),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // if (_hasInternet &&
          //     !_isCheckingStorage &&
          //     storeSuggestionDismissedAsync.value == false &&
          //     _showSuggestionBar)
          //   Positioned(
          //     bottom: 4,
          //     left: 0,
          //     right: 0,
          //     child: Padding(
          //       padding: const EdgeInsets.symmetric(horizontal: 16),
          //       child: Container(
          //         padding: const EdgeInsets.all(16),
          //         decoration: BoxDecoration(
          //           color: white,
          //           borderRadius: BorderRadius.circular(20),
          //           boxShadow: [
          //             BoxShadow(
          //               color: black.withOpacity(0.1),
          //               blurRadius: 20,
          //               offset: const Offset(0, 4),
          //             ),
          //           ],
          //           border: Border.all(color: primaryYellow.withOpacity(0.2)),
          //         ),
          //         child: Row(
          //           children: [
          //             Container(
          //               width: 48,
          //               height: 48,
          //               decoration: BoxDecoration(
          //                 gradient: LinearGradient(
          //                   colors: [primaryYellow, accentYellow],
          //                   begin: Alignment.topLeft,
          //                   end: Alignment.bottomRight,
          //                 ),
          //                 borderRadius: BorderRadius.circular(14),
          //               ),
          //               child: const Icon(
          //                 Icons.add_business_rounded,
          //                 color: white,
          //                 size: 24,
          //               ),
          //             ),
          //             const SizedBox(width: 16),
          //             Expanded(
          //               child: Column(
          //                 crossAxisAlignment: CrossAxisAlignment.start,
          //                 children: [
          //                   Text(
          //                     tr('store_suggestion.title'),
          //                     style: const TextStyle(
          //                       fontSize: 15,
          //                       fontWeight: FontWeight.w800,
          //                       color: black,
          //                     ),
          //                   ),
          //                   const SizedBox(height: 4),
          //                   Text(
          //                     tr('store_suggestion.subtitle'),
          //                     style: const TextStyle(
          //                       fontSize: 12,
          //                       color: greyText,
          //                     ),
          //                   ),
          //                 ],
          //               ),
          //             ),
          //             const SizedBox(width: 12),
          //             ElevatedButton(
          //               onPressed: _showStoreSuggestionSheet,
          //               style: ElevatedButton.styleFrom(
          //                 backgroundColor: secondaryRed,
          //                 foregroundColor: white,
          //                 padding: const EdgeInsets.symmetric(
          //                   horizontal: 16,
          //                   vertical: 10,
          //                 ),
          //                 shape: RoundedRectangleBorder(
          //                   borderRadius: BorderRadius.circular(12),
          //                 ),
          //                 elevation: 0,
          //               ),
          //               child: Text(
          //                 tr('common.suggest'),
          //                 style: const TextStyle(
          //                   fontSize: 13,
          //                   fontWeight: FontWeight.w700,
          //                 ),
          //               ),
          //             ),
          //             const SizedBox(width: 8),
          //             IconButton(
          //               onPressed: _handleDismissStoreSuggestion,
          //               icon: const Icon(
          //                 Icons.close_rounded,
          //                 color: greyText,
          //                 size: 20,
          //               ),
          //               padding: EdgeInsets.zero,
          //               constraints: const BoxConstraints(),
          //             ),
          //           ],
          //         ),
          //       ),
          //     ),
          //   ),
        ],
      ),
      bottomNavigationBar: _buildBottomNavBar(),
    );
  }

  Widget _buildBottomNavBar() {
    // Rebuild labels when app language changes.
    context.locale;
    final showChats = _hasActiveChats;
    final visualSelected = _visualBottomIndex(showChats);
    final items = <BottomNavigationBarItem>[
      _navItem(
        logicalIndex: 0,
        visualSelected: visualSelected,
        showChats: showChats,
        icon: Icons.home_rounded,
        label: _navLabel('home', 'Home'),
      ),
      if (showChats)
        _navItem(
          logicalIndex: 1,
          visualSelected: visualSelected,
          showChats: showChats,
          icon: Icons.chat_bubble_rounded,
          label: _navLabel('chats', 'Chats'),
        ),
      _navItem(
        logicalIndex: 2,
        visualSelected: visualSelected,
        showChats: showChats,
        icon: Icons.favorite_rounded,
        label: _navLabel('favorites', 'Favorites'),
      ),
      _navItem(
        logicalIndex: 3,
        visualSelected: visualSelected,
        showChats: showChats,
        icon: Icons.shopping_cart_rounded,
        label: _navLabel('cart', 'Cart'),
      ),
      _navItem(
        logicalIndex: 4,
        visualSelected: visualSelected,
        showChats: showChats,
        icon: Icons.person_rounded,
        label: _navLabel('you', 'You'),
      ),
    ];

    return Container(
      decoration: BoxDecoration(
        color: white,
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.08),
            blurRadius: 20,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: BottomNavigationBar(
        currentIndex: visualSelected.clamp(0, items.length - 1),
        onTap: (index) => _handleTabNavigation(index),
        type: BottomNavigationBarType.fixed,
        backgroundColor: white,
        selectedItemColor: secondaryRed,
        unselectedItemColor: greyText,
        selectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
        unselectedLabelStyle: const TextStyle(
          fontWeight: FontWeight.w400,
          fontSize: 12,
        ),
        items: items,
      ),
    );
  }
}
