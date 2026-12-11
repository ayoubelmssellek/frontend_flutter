import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/core/chat_inbox_rules.dart';
import 'package:food_app/core/error_mapper.dart';
import 'package:food_app/core/message_handler.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/pages/auth/login_page.dart';
import 'package:food_app/pages/cart/cart_checkout_nav.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/pages/home/favorites_page.dart';
import 'package:food_app/pages/home/profile_page/widgets/client_profile.dart';
import 'package:food_app/pages/home/profile_page/widgets/guest_profile.dart';
import 'package:food_app/pages/service_requests/client_service_requests_page.dart';
import 'package:food_app/providers/auth_providers.dart';
import 'package:food_app/providers/order_providers.dart';
import 'package:food_app/providers/service_request_providers.dart';
import 'package:food_app/services/active_route.dart';
import 'package:food_app/services/error_handler_service.dart';
import 'package:food_app/core/secure_storage.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_chrome.dart';
import 'package:food_app/theme/app_dialogs.dart';

// Profile state provider to manage profile data
final profileStateProvider =
    StateNotifierProvider<ProfileStateNotifier, ProfileState>((ref) {
      return ProfileStateNotifier(ref);
    });

String _tr(String key, String fallback) {
  try {
    final translation = key.tr();
    return translation == key ? fallback : translation;
  } catch (e) {
    return fallback;
  }
}

class ProfileState {
  final bool isLoading;
  final bool isLoggedIn;
  final Map<String, dynamic>? userData;
  final String? errorMessage;
  final bool hasTokenError;

  const ProfileState({
    this.isLoading = true,
    this.isLoggedIn = false,
    this.userData,
    this.errorMessage,
    this.hasTokenError = false,
  });

  ProfileState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    Map<String, dynamic>? userData,
    String? errorMessage,
    bool? hasTokenError,
  }) {
    return ProfileState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      userData: userData ?? this.userData,
      errorMessage: errorMessage ?? this.errorMessage,
      hasTokenError: hasTokenError ?? this.hasTokenError,
    );
  }
}

class ProfileStateNotifier extends StateNotifier<ProfileState> {
  final Ref ref;

  bool _loadingInProgress = false;

  ProfileStateNotifier(this.ref) : super(const ProfileState()) {
    ref.listen<bool>(authStateProvider, (previous, next) {
      if (next == true && !_loadingInProgress) {
        _loadUserData();
      } else if (next == false) {
        state = state.copyWith(
          isLoggedIn: false,
          userData: null,
          isLoading: false,
          hasTokenError: false,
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
      // ✅ CHECK: First check secure storage for login status
      final hasToken = await SecureStorage.getToken();
      final isLoggedInStorage = await SecureStorage.isLoggedIn();

      // User is logged in if they have a token AND isLogged flag is true
      final isLogged =
          hasToken != null && hasToken.isNotEmpty && isLoggedInStorage;

      // Update auth state provider if needed
      if (ref.read(authStateProvider) != isLogged) {
        ref.read(authStateProvider.notifier).state = isLogged;
      }

      state = state.copyWith(
        // Keep current content visible when we already have user data.
        isLoading: state.userData == null,
        isLoggedIn: isLogged,
        hasTokenError: false,
      );

      if (isLogged) {
        await _loadUserData(skipTokenCheck: true);
      } else {
        // User is not logged in - treat as guest mode
        state = state.copyWith(
          isLoading: false,
          isLoggedIn: false,
          hasTokenError: false,
          userData: null,
          errorMessage: null,
        );
      }
    } catch (e) {
      final isGuestModeError =
          e.toString().toLowerCase().contains('token not provided') ||
          e.toString().toLowerCase().contains('token absent');

      if (!isGuestModeError) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: _tr(
            "profile_page.Failed_to_check_authentication_status",
            "Failed to check authentication status",
          ),
          hasTokenError: false,
        );
      } else {
        // Guest mode error - just set as not logged in
        state = state.copyWith(
          isLoading: false,
          isLoggedIn: false,
          hasTokenError: false,
          userData: null,
          errorMessage: null,
        );
      }
    }
  }

  Future<void> _loadUserData({bool skipTokenCheck = false}) async {
    _loadingInProgress = true;
    try {
      state = state.copyWith(
        // Avoid full-page loading flash on revisit when data already exists.
        isLoading: state.userData == null,
        hasTokenError: false,
      );

      if (!skipTokenCheck) {
        // Verify token still exists before making API call
        final token = await SecureStorage.getToken();
        final isLoggedInStorage = await SecureStorage.isLoggedIn();

        if (token == null || token.isEmpty || !isLoggedInStorage) {
          state = state.copyWith(
            isLoading: false,
            isLoggedIn: false,
            userData: null,
            errorMessage: null,
            hasTokenError: false,
          );
          ref.read(authStateProvider.notifier).state = false;
          _loadingInProgress = false;
          return;
        }
      }

      final result = await ref.read(authRepositoryProvider).getCurrentUser();

      if (result['success'] == true && result['data'] != null) {
        // ✅ SUCCESS: Clear ALL error states and set user data
        state = ProfileState(
          userData: result['data'],
          isLoading: false,
          errorMessage: null,
          isLoggedIn: true,
          hasTokenError: false,
        );
        _loadingInProgress = false;
      } else {
        final message = result['message'] ?? '';
        final isTokenError = ErrorHandlerService.isTokenError(message);

        // ✅ Check if it's a guest mode error (token not provided)
        final isGuestModeError =
            message.toLowerCase().contains('token not provided') ||
            message.toLowerCase().contains('token absent');

        _loadingInProgress = false;
        if (isTokenError && !isGuestModeError) {
          // Real token error (expired, invalid, etc.)
          state = state.copyWith(
            isLoading: false,
            isLoggedIn: false,
            errorMessage: null,
            hasTokenError: true,
          );
        } else {
          // Guest mode error or other error
          state = state.copyWith(
            isLoading: false,
            isLoggedIn: false,
            errorMessage: _tr(
              "profile_page.Failed_to_load_user_data",
              "Failed to load user data",
            ),
            hasTokenError: false,
          );
        }
      }
    } catch (e) {
      _loadingInProgress = false;
      final isTokenError = ErrorHandlerService.isTokenError(e);
      final isGuestModeError =
          e.toString().toLowerCase().contains('token not provided') ||
          e.toString().toLowerCase().contains('token absent');

      if (isTokenError && !isGuestModeError) {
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
    // ✅ CHECK: Verify login status from storage first
    final token = await SecureStorage.getToken();
    final isLoggedInStorage = await SecureStorage.isLoggedIn();

    if (token != null && token.isNotEmpty && isLoggedInStorage) {
      await _loadUserData();
    } else {
      // Not logged in - clear state
      state = state.copyWith(
        isLoading: false,
        isLoggedIn: false,
        userData: null,
        errorMessage: null,
        hasTokenError: false,
      );
      ref.read(authStateProvider.notifier).state = false;
    }
  }

  void updateUserData(Map<String, dynamic> newUserData) {
    if (state.userData != null) {
      // Create a deep copy and merge the data
      final updatedUserData = Map<String, dynamic>.from(state.userData!);
      updatedUserData.addAll(newUserData);

      state = state.copyWith(userData: updatedUserData);
    } else {
      state = state.copyWith(userData: newUserData);
    }
  }

  void clearError() {
    state = state.copyWith(errorMessage: null, hasTokenError: false);
  }

  Future<void> setGuestMode() async {
    // Clear secure storage
    await SecureStorage.deleteToken();
    try {
      await ApiClient.clearAuthHeader();
    } catch (_) {}

    // ✅ Update state - create fresh state to ensure clean transition
    state = const ProfileState(
      isLoggedIn: false,
      userData: null,
      errorMessage: null,
      isLoading: false,
      hasTokenError: false,
    );
    
    // Also update auth state
    ref.read(authStateProvider.notifier).state = false;
  }
}

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  bool _hasHandledTokenNavigation = false;

  @override
  void initState() {
    super.initState();
    ActiveRoute.enter(ActiveRoute.profile);
    _hasHandledTokenNavigation = false;
  }

  @override
  void dispose() {
    ActiveRoute.leave(ActiveRoute.profile);
    _hasHandledTokenNavigation = false;
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    await ref.read(profileStateProvider.notifier).refreshProfile();
  }

  @override
  Widget build(BuildContext context) {
    final profileState = ref.watch(profileStateProvider);

    _handleTokenErrors(profileState, context);

    // ✅ Check if we should automatically show guest profile for token not provided
    if (!profileState.isLoading &&
        profileState.errorMessage != null &&
        profileState.errorMessage!.toLowerCase().contains(
          'token not provide',
        )) {
      // Force guest mode when token not provided
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(profileStateProvider.notifier).setGuestMode();
      });
    }

    return Scaffold(
      backgroundColor: greyBg,
      appBar: AppChrome.bar(
        title: Text(_tr("profile_page.profile", "Profile")),
      ),
      body: RefreshIndicator(
        onRefresh: _handleRefresh,
        color: AppColors.primary,
        backgroundColor: Colors.white,
        child: _buildContent(profileState),
      ),
      bottomNavigationBar: _buildBottomNavigationBar(),
    );
  }

  bool get _hasActiveChats {
    if (!ref.watch(authStateProvider)) return false;
    final orders =
        ref.watch(activeClientOrdersProvider).valueOrNull ?? const [];
    if (orders.any(ChatInboxRules.clientOrderInInbox)) return true;
    final reqs = ref.watch(clientServiceRequestsProvider);
    return reqs.any(ChatInboxRules.serviceRequestInInbox);
  }

  String _navLabel(String key, String fallback) {
    final nested = 'home_page.$key';
    try {
      final t = nested.tr();
      if (t.isNotEmpty && t != nested && !t.startsWith('home_page.')) {
        return t;
      }
    } catch (_) {}
    return fallback;
  }

  BottomNavigationBarItem _navItem({
    required bool selected,
    required IconData icon,
    required String label,
  }) {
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

  Widget _buildBottomNavigationBar() {
    // Rebuild labels when app language changes.
    context.locale;
    final showChats = _hasActiveChats;
    // You is always the last tab.
    final youIndex = showChats ? 4 : 3;
    final items = <BottomNavigationBarItem>[
      _navItem(
        selected: false,
        icon: Icons.home_rounded,
        label: _navLabel('home', 'Home'),
      ),
      if (showChats)
        _navItem(
          selected: false,
          icon: Icons.chat_bubble_rounded,
          label: _navLabel('chats', 'Chats'),
        ),
      _navItem(
        selected: false,
        icon: Icons.favorite_rounded,
        label: _navLabel('favorites', 'Favorites'),
      ),
      _navItem(
        selected: false,
        icon: Icons.shopping_cart_rounded,
        label: _navLabel('cart', 'Cart'),
      ),
      _navItem(
        selected: true,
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
        currentIndex: youIndex.clamp(0, items.length - 1),
        onTap: (visualIndex) {
          final int logical;
          if (showChats) {
            logical = visualIndex;
          } else {
            logical = visualIndex == 0 ? 0 : visualIndex + 1;
          }

          switch (logical) {
            case 0:
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const ClientHomePage()),
              );
              break;
            case 1:
              final loggedIn = ref.read(authStateProvider);
              if (!loggedIn) {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                );
                return;
              }
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ClientServiceRequestsPage(),
                ),
              );
              break;
            case 2:
              final loggedIn = ref.read(authStateProvider);
              if (!loggedIn) {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                );
                return;
              }
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FavoritesPage()),
              );
              break;
            case 3:
              openCartCheckoutOrWeighableRequest(context, ref);
              break;
            case 4:
              // Already on You / Profile.
              break;
          }
        },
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

  Widget _buildContent(ProfileState profileState) {
    // ✅ Check for token not provided error first
    if (!profileState.isLoading &&
        profileState.errorMessage != null &&
        profileState.errorMessage!.toLowerCase().contains(
          'token not provide',
        )) {
      // Show guest profile immediately for token not provided errors
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: const GuestProfile(),
      );
    }

    if (profileState.isLoading) {
      return _buildSkeletonLoading();
    } else if (profileState.errorMessage != null) {
      return _buildErrorState(profileState, context);
    } else if (profileState.isLoggedIn && profileState.userData != null) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ClientProfile(
          onLogout: () => _logout(context, ref),
          onRefresh: () =>
              ref.read(profileStateProvider.notifier).refreshProfile(),
        ),
      );
    } else {
      // ✅ Regular guest mode (not from error)
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: const GuestProfile(),
      );
    }
  }

  void _handleTokenErrors(ProfileState state, BuildContext context) {
    if (_hasHandledTokenNavigation || !mounted) return;

    // Skip token not provided errors
    if (state.errorMessage != null &&
        state.errorMessage!.toLowerCase().contains('token not provide')) {
      return;
    }

    // Only handle token errors that are NOT "token not provided" type
    if (state.hasTokenError && !_isGuestModeTokenError(state)) {
      _hasHandledTokenNavigation = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ErrorHandlerService.handleApiError(
          error: _tr(
            "profile_page.session_expired_message",
            "Your session has expired. Please login again.",
          ),
          context: context,
          skipGuestModeErrors: true,
        );
      });
    }
  }

  bool _isGuestModeTokenError(ProfileState state) {
    // Check if the error message indicates a "token not provided" scenario
    if (state.errorMessage != null) {
      final errorLower = state.errorMessage!.toLowerCase();
      return errorLower.contains('token not provided') ||
          errorLower.contains('token absent');
    }
    return false;
  }

  Widget _buildSkeletonLoading() {
    const Color lightGrey = Color(0xFFF0F0F0);
    const Color black = Color(0xFF000000);

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // User header skeleton
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: black.withOpacity(0.05),
                  blurRadius: 6,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                // Avatar skeleton
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(height: 16),
                // Name skeleton
                Container(
                  width: 150,
                  height: 20,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                // Phone skeleton
                Container(
                  width: 120,
                  height: 16,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Account section skeleton
          _buildSectionSkeleton('My Account', 2),
          const SizedBox(height: 20),

          // Settings section skeleton
          _buildSectionSkeleton('Settings', 3),
          const SizedBox(height: 20),

          // Support section skeleton
          _buildSectionSkeleton('Support', 2),
        ],
      ),
    );
  }

  Widget _buildSectionSkeleton(String title, int itemCount) {
    const Color white = Color(0xFFFFFFFF);
    const Color black = Color(0xFF000000);
    const Color lightGrey = Color(0xFFF0F0F0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: black.withOpacity(0.05),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section title skeleton
          Container(
            width: 120,
            height: 20,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 16),

          // Section items skeleton
          ...List.generate(itemCount, (index) => _buildMenuItemSkeleton()),
        ],
      ),
    );
  }

  Widget _buildMenuItemSkeleton() {
    const Color lightGrey = Color(0xFFF0F0F0);
    const Color lighterGrey = Color(0xFFF8F8F8);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          // Icon skeleton
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          const SizedBox(width: 16),
          // Text skeleton
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  height: 16,
                  decoration: BoxDecoration(
                    color: lightGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 150,
                  height: 12,
                  decoration: BoxDecoration(
                    color: lighterGrey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          // Arrow skeleton
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: lightGrey,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(ProfileState state, BuildContext context) {
    // ✅ Check if it's a "token not provided" error
    if (state.errorMessage != null &&
        state.errorMessage!.toLowerCase().contains('token not provide')) {
      // Automatically show guest profile for token not provided
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: const GuestProfile(),
      );
    }

    return RefreshIndicator(
      onRefresh: _handleRefresh,
      color: AppColors.primary,
      backgroundColor: Colors.white,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.8,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withOpacity(0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.error_outline,
                      size: 40,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _tr(
                      "profile_page.profile_load_error",
                      "Profile Load Error",
                    ),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF000000),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    state.errorMessage ??
                        _tr(
                          "profile_page.Failed_to_load_user_data",
                          "Failed to load user data",
                        ),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF666666)),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ElevatedButton(
                        onPressed: () async {
                          // ✅ Clear error state before retrying
                          ref.read(profileStateProvider.notifier).clearError();
                          
                          // Force immediate refresh
                          await ref
                              .read(profileStateProvider.notifier)
                              .refreshProfile();
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(_tr("profile_page.retry", "Retry")),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: () async {
                          try {
                            // ✅ Wait for setGuestMode to complete
                            await ref
                                .read(profileStateProvider.notifier)
                                .setGuestMode();

                            // ✅ Use MessageHandler for success message
                            if (mounted) {
                              MessageHandler.showMessage(
                                context,
                                'profile_page.guest_mode_activated',
                              );
                            }
                          } catch (e) {
                            // ✅ Use ErrorMapper for error handling
                            if (e is DioException) {
                              final errorKey = ErrorMapper.handleDioError(e);
                              MessageHandler.showMessage(context, errorKey);
                            } else {
                              final errorKey = ErrorMapper.handleGenericError(
                                e,
                              );
                              MessageHandler.showMessage(context, errorKey);
                            }
                          }
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          side: BorderSide(color: AppColors.primary),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          _tr(
                            "profile_page.continue_as_guest",
                            "Continue as Guest",
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _logout(BuildContext context, WidgetRef ref) {
    AppDialog.showLogout(
      context: context,
      title: _tr('profile_page.logout', 'Logout'),
      message: _tr(
        'profile_page.logout_confirmation',
        'Are you sure you want to logout?',
      ),
      confirmLabel: _tr('profile_page.logout', 'Logout'),
      cancelLabel: _tr('common.cancel', 'Cancel'),
      loadingLabel: _tr('profile_page.logging_out', 'Logging out...'),
      onLogout: () async {
        try {
          final authRepo = ref.read(authRepositoryProvider);
          await authRepo.logout();

          await SecureStorage.deleteToken();

          ref.read(authStateProvider.notifier).state = false;
          await ref.read(profileStateProvider.notifier).setGuestMode();
          return true;
        } catch (e) {
          if (e is DioException) {
            final errorKey = ErrorMapper.handleDioError(e);

            if (errorKey.contains('unauthenticated') ||
                errorKey.contains('token') ||
                errorKey == 'auth.errors.unauthenticated') {
              MessageHandler.showMessage(
                context,
                'profile_page.please_sign_in',
              );
              return false;
            }
          } else if (e is String && e.contains('unauthenticated')) {
            MessageHandler.showMessage(
              context,
              'profile_page.please_sign_in',
            );
            return false;
          }

          await SecureStorage.deleteToken();
          await ref.read(profileStateProvider.notifier).setGuestMode();

          MessageHandler.showMessage(
            context,
            'profile_page.logged_out_locally',
          );
          return true;
        }
      },
      onSuccess: () {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      },
    );
  }
}