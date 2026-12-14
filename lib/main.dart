// ignore_for_file: empty_catches

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:ui' as ui;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:food_app/config/driver_app_migration_config.dart';
import 'package:food_app/pages/welcome/driver_download_dialog.dart';
import 'package:food_app/config/google_maps_config.dart';
import 'package:food_app/config/service_areas_config.dart';
import 'package:food_app/services/location/location_service.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/core/device_identity.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
// ❌ REMOVED: import 'package:food_app/services/location_service_widget.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/widgets/main_file_widgets/notification_service.dart';
import 'package:food_app/router/app_router.dart';
import 'package:food_app/services/deep_link_service.dart';
import 'package:food_app/services/notification_navigation_service.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:food_app/widgets/tracking/tracking_stop_listener.dart';
import 'package:food_app/theme/app_colors.dart';
import 'package:food_app/theme/app_theme.dart';
import 'package:food_app/theme/app_text_styles.dart';
import 'package:food_app/theme/system_inset.dart';
import 'package:food_app/utils/keyboard_dismiss.dart';
import 'package:food_app/core/firebase_auth_service.dart';
import 'package:food_app/services/analytics_service.dart';
import 'package:food_app/services/meta_ads_service.dart';
import 'package:food_app/services/feature_flags_service.dart';
import 'package:food_app/reel_system/services/reel_session.dart';
import 'package:food_app/services/home_snap_cache.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Reduce platform-view crashes on some Android devices by forcing
  // hybrid composition for Google Maps.
  if (Platform.isAndroid) {
    final mapsImplementation = GoogleMapsFlutterPlatform.instance;
    if (mapsImplementation is GoogleMapsFlutterAndroid) {
      mapsImplementation.useAndroidViewSurface = true;
    }
  }

  // Keep the iOS/Android status bar visible with dark icons.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark, // Android
      statusBarBrightness: Brightness.light, // iOS
    ),
  );
  await dotenv.load(fileName: ".env");
  await GoogleMapsConfig.load();

  if (!GoogleMapsConfig.isConfigured) {
    throw Exception('Google Maps API key not configured');
  }

  // 3. Initialize Service Areas
  await ServiceAreasConfig.initialize();

  // 4. Initialize Location Service
  await LocationService().initialize();

  // 5. Initialize EasyLocalization
  EasyLocalization.logger.enableLevels = [];
  await EasyLocalization.ensureInitialized();

  // 6. Load saved locale
  final prefs = await SharedPreferences.getInstance();
  final String? savedLangCode = prefs.getString('locale');
  final Locale startLocale = savedLangCode != null
      ? Locale(savedLangCode)
      : const Locale('ar');

  // Warm home snapshots into memory so types/banners can paint without skeleton.
  await HomeSnapCache.warm(languageCode: startLocale.languageCode);
  await FeatureFlagsService.instance.warm();

  // 7. Initialize Firebase
  try {
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    final opened = await FirebaseMessaging.instance.getInitialMessage();
    final openedData = opened?.data;
    if (openedData != null && openedData.isNotEmpty) {
      final data = Map<String, dynamic>.from(openedData);
      if (await NotificationNavigationService.claimProcessLaunch(
        'fcm',
        NotificationNavigationService.fcmLaunchStamp(data),
      )) {
        NotificationNavigationService.rememberLaunchData(data);
      }
    }
  } catch (e) {}

  // 8. Initialize API Client
  await DeviceIdentity.warm();
  ApiClient.init();

  // 9. Run app
  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('ar'), Locale('en'), Locale('fr')],
      path: 'assets/translations',
      fallbackLocale: const Locale('ar'),
      startLocale: startLocale,
      saveLocale: true,
      child: const ProviderScope(child: MyApp()),
    ),
  );
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  AppInitializationResult? _appInitResult;
  bool _notificationsEnabled = false;
  String _permissionStatus = 'Checking...';
  DeepLinkService? _deepLinkService;

  @override
  void initState() {
    super.initState();
    AppRouter.create(
      boot: const TrackingStopListener(child: _AppStartSplash()),
      observers: [AppAnalytics.observer, reelRouteObserver],
    );
    WidgetsBinding.instance.addObserver(this);
    _initializeApp();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deepLinkService?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(FeatureFlagsService.instance.refreshOnResume());
      unawaited(_refreshFcmTokenOnResume());
    }
  }

  Future<void> _refreshFcmTokenOnResume() async {
    try {
      final userData = _appInitResult?.userData;
      if (userData == null) return;
      final role = userData['role_name']?.toString().toLowerCase() ??
          userData['role']?.toString().toLowerCase();
      if (DriverAppMigrationConfig.shouldSkipClientFcmRegistration(role)) {
        return;
      }
      final token = await ref.read(fcmManagerProvider).getToken();
      if (token == null || token.isEmpty) return;
      await _sendFcmTokenToServer(token, userData);
    } catch (_) {}
  }

  Future<void> _initializeApp() async {
    try {
      final fcmManager = ref.read(fcmManagerProvider);

      // Route user as fast as possible; background tasks run after first page.
      final result = await AppInitializationService(
        ref,
      ).initializeApp(navKey: AppRouter.navigatorKey);

      if (!mounted) return;
      setState(() => _appInitResult = result);

      // go_router replaces the splash with the role home.
      AppRouter.goHome(result.initialPage);
      NotificationNavigationService.markHomeReady();

      if (DriverAppMigrationConfig.promptAfterStart && mounted) {
        DriverAppMigrationConfig.promptAfterStart = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = AppRouter.navigatorKey.currentContext;
          if (ctx != null && ctx.mounted) showDriverDownloadDialog(ctx);
        });
      }

      // Fire-and-forget: FCM + permissions + update check after UI is shown
      unawaited(_postInitTasks(fcmManager, result));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _appInitResult = AppInitializationResult(
          fcmToken: null,
          initialPage: const ClientHomePage(),
          userData: null,
          isLoading: false,
        );
      });
      AppRouter.goHome(const ClientHomePage());
      NotificationNavigationService.markHomeReady();
    }
  }

  Future<void> _postInitTasks(
    FCMManager fcmManager,
    AppInitializationResult result,
  ) async {
    try {
      unawaited(FeatureFlagsService.instance.refreshInBackground());
      // Keep these network/IO operations fully off the splash path.
      // Firebase Auth: custom token when needed (chat/RTDB) — never anonymous.
      unawaited(FirebaseAuthService.clearAnonymousSessionIfAny());
      final notificationService = ref.read(notificationServiceProvider);
      await notificationService.initialize(
        onNotificationTapped: _handleLocalNotificationTap,
      );
      await fcmManager.initialize();
      await _checkNotificationPermissionStatus(fcmManager);

      if (result.userData != null) {
        final role = result.userData!['role_name']?.toString().toLowerCase() ??
            result.userData!['role']?.toString().toLowerCase();
        // Migration gate: never steal the dedicated driver-app push token.
        if (!DriverAppMigrationConfig.shouldSkipClientFcmRegistration(role)) {
          final token = await fcmManager.getToken();
          if (token != null) {
            _sendFcmTokenToServer(token, result.userData!);
          }
          fcmManager.listenTokenRefresh((newToken) async {
            await _sendFcmTokenToServer(newToken, result.userData!);
          });
        }
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (AppRouter.navigatorKey.currentContext != null) {
          AppInitializationService.checkForUpdatesAfterNavigation(
            AppRouter.navigatorKey.currentContext!,
            ref,
          );
        }
      });

      // Deep links: handles Instagram story links and other in-app navigation
      _deepLinkService = DeepLinkService(ref: ref, navigatorKey: AppRouter.navigatorKey);
      await _deepLinkService!.init();

      // Meta App Events + iOS ATT (after UI is up so the tracking dialog can show)
      unawaited(MetaAdsService.initialize());
    } catch (_) {}
  }

  void _handleLocalNotificationTap(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.trim().isEmpty) return;

    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return;

      NotificationNavigationService.navigateFromData(
        navigatorKey: AppRouter.navigatorKey,
        data: Map<String, dynamic>.from(decoded),
        maintenanceGuard: (context) =>
            AppInitializationService.blockIfMaintenanceMode(
              context,
              ref,
              refreshStatus: true,
            ),
      );
    } catch (_) {}
  }

  Future<void> _checkNotificationPermissionStatus(FCMManager fcmManager) async {
    try {
      _notificationsEnabled = await fcmManager.areNotificationsEnabled();

      if (Platform.isIOS) {
        final settings = await FirebaseMessaging.instance
            .getNotificationSettings();
        _permissionStatus = _getIOSPermissionStatus(
          settings.authorizationStatus,
        );
      } else if (Platform.isAndroid) {
        final status = await Permission.notification.status;
        _permissionStatus = _getAndroidPermissionStatus(status);
      }
    } catch (e) {
      _permissionStatus = 'Error: $e';
    }
  }

  String _getIOSPermissionStatus(AuthorizationStatus status) {
    switch (status) {
      case AuthorizationStatus.authorized:
        return 'Authorized';
      case AuthorizationStatus.denied:
        return 'Denied';
      case AuthorizationStatus.notDetermined:
        return 'Not Determined';
      case AuthorizationStatus.provisional:
        return 'Provisional';
      default:
        return 'Unknown';
    }
  }

  String _getAndroidPermissionStatus(PermissionStatus status) {
    switch (status) {
      case PermissionStatus.granted:
        return 'Granted';
      case PermissionStatus.denied:
        return 'Denied';
      case PermissionStatus.restricted:
        return 'Restricted';
      case PermissionStatus.limited:
        return 'Limited';
      case PermissionStatus.permanentlyDenied:
        return 'Permanently Denied';
      default:
        return 'Unknown';
    }
  }

  Future<void> _sendFcmTokenToServer(
    String fcmToken,
    Map<String, dynamic> userData,
  ) async {
    try {
      final result = await ref.read(updateFcmTokenProvider(fcmToken).future);

      if (result['success'] == true) {
        final role = userData['role_name']?.toString().toLowerCase();
      }
    } catch (e) {}
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      routerConfig: AppRouter.router,
      title: 'Uniqque',
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final isArabic = context.locale.languageCode.toLowerCase().startsWith(
          'ar',
        );
        return Directionality(
          textDirection: isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
          child: DefaultTextStyle(
            style: AppTextStyles.cairo(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: AppColors.body,
            ),
            child: Actions(
              actions: <Type, Action<Intent>>{
                // Android leaves a phone pad open on a finger tap.
                EditableTextTapOutsideIntent:
                    CallbackAction<EditableTextTapOutsideIntent>(
                  onInvoke: (EditableTextTapOutsideIntent intent) {
                    KeyboardDismissOnTap.unfocus();
                    return null;
                  },
                ),
              },
              child: _StableNavInset(child: child ?? const SizedBox.shrink()),
            ),
          ),
        );
      },
      theme: AppTheme.light,
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
    );
  }
}

/// Same picture as the native splash, then a small pulse.
/// First frame is scale 1 so the handoff does not jump.
class _AppStartSplash extends StatefulWidget {
  const _AppStartSplash();

  @override
  State<_AppStartSplash> createState() => _AppStartSplashState();
}

class _AppStartSplashState extends State<_AppStartSplash>
    with SingleTickerProviderStateMixin {
  static const _splashYellow = Color(0xFFCFC000);

  late final AnimationController _controller;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _scale = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _splashYellow,
      body: Center(
        child: _SplashLogo(scale: _scale),
      ),
    );
  }
}

/// Keeps the system-bar gap without rebuilding the navigator in the same
/// frame as a route push. A rebuild then hits Navigator's locked assert.
class _StableNavInset extends StatefulWidget {
  const _StableNavInset({required this.child});

  final Widget child;

  @override
  State<_StableNavInset> createState() => _StableNavInsetState();
}

class _StableNavInsetState extends State<_StableNavInset> {
  MediaQueryData? _media;
  double _bottom = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextMedia = MediaQuery.of(context);
    final nextBottom = systemNavInset(context);
    if (_media == null) {
      _media = nextMedia;
      _bottom = nextBottom;
      return;
    }
    if (_media == nextMedia && _bottom == nextBottom) return;
    final capturedMedia = nextMedia;
    final capturedBottom = nextBottom;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_media == capturedMedia && _bottom == capturedBottom) return;
      setState(() {
        _media = capturedMedia;
        _bottom = capturedBottom;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = _media;
    if (media == null) return widget.child;
    return Padding(
      padding: EdgeInsets.only(bottom: _bottom),
      child: MediaQuery(
        data: media.copyWith(
          padding: media.padding.copyWith(bottom: 0),
          viewPadding: media.viewPadding.copyWith(bottom: 0),
        ),
        child: widget.child,
      ),
    );
  }
}

class _SplashLogo extends StatelessWidget {
  const _SplashLogo({required this.scale});

  final Animation<double> scale;

  @override
  Widget build(BuildContext context) {
    return ScaleTransition(
      scale: scale,
      child: Image.asset(
        'assets/images/splash_img.png',
        width: 200,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      ),
    );
  }
}
