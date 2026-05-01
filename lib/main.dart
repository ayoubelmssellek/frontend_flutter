// ignore_for_file: empty_catches

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:ui' as ui;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:food_app/config/google_maps_config.dart';
import 'package:food_app/config/service_areas_config.dart';
import 'package:food_app/services/location/location_service.dart';
import 'package:food_app/core/api_client.dart';
import 'package:food_app/pages/home/client_home_page.dart';
import 'package:food_app/providers/auth_providers.dart';
// ❌ REMOVED: import 'package:food_app/services/location_service_widget.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:food_app/widgets/main_file_widgets/app_initialization_service.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:food_app/widgets/main_file_widgets/notification_service.dart';
import 'package:food_app/services/deep_link_service.dart';
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_maps_flutter_android/google_maps_flutter_android.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';

void main() async {
  final startupWatch = Stopwatch()..start();
  void logFlow(String message) {
    if (kDebugMode) {
      debugPrint('[FLOW +${startupWatch.elapsedMilliseconds}ms] $message');
    }
  }

  WidgetsFlutterBinding.ensureInitialized();
  logFlow('main: bindings initialized');

  // Reduce platform-view crashes on some Android devices by forcing
  // hybrid composition for Google Maps.
  if (Platform.isAndroid) {
    final mapsImplementation = GoogleMapsFlutterPlatform.instance;
    if (mapsImplementation is GoogleMapsFlutterAndroid) {
      mapsImplementation.useAndroidViewSurface = true;
    }
  }
  logFlow('main: android platform setup done');

  // Force dark status bar icons (black) on iOS and Android globally
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark, // Android
      statusBarBrightness: Brightness.light, // iOS
    ),
  );
  logFlow('main: system overlay style set');
  await dotenv.load(fileName: ".env");
  logFlow('main: dotenv loaded');

  // 2. Validate Google Maps is configured
  if (!GoogleMapsConfig.isConfigured) {
    throw Exception('❌ Google Maps API key not configured!');
  }
  logFlow('main: maps config validated');

  // 3. Initialize Service Areas
  await ServiceAreasConfig.initialize();
  logFlow('main: service areas initialized');

  // 4. Initialize Location Service
  await LocationService().initialize();
  logFlow('main: location service initialized');

  // 5. Initialize EasyLocalization
  await EasyLocalization.ensureInitialized();
  logFlow('main: localization initialized');

  // 6. Load saved locale
  final prefs = await SharedPreferences.getInstance();
  final String? savedLangCode = prefs.getString('locale');
  final Locale startLocale = savedLangCode != null
      ? Locale(savedLangCode)
      : const Locale('ar');
  logFlow('main: start locale resolved = ${startLocale.languageCode}');

  // 7. Initialize Firebase
  try {
    await Firebase.initializeApp();
    logFlow('main: firebase initialized');
  } catch (e) {}

  // 8. Initialize API Client
  ApiClient.init();
  logFlow('main: api client initialized');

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
  logFlow('main: runApp called');
}

Future<void> _ensureFirebaseAnonymousSignIn() async {
  try {
    // Firebase.initializeApp() is awaited in main before this runs.
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  } catch (_) {}
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  final Stopwatch _appWatch = Stopwatch()..start();
  AppInitializationResult? _appInitResult;
  bool _isInitializing = true;
  bool _notificationsEnabled = false;
  String _permissionStatus = 'Checking...';
  DeepLinkService? _deepLinkService;

  void _logFlow(String message) {
    if (kDebugMode) {
      debugPrint('[FLOW +${_appWatch.elapsedMilliseconds}ms] $message');
    }
  }

  @override
  void initState() {
    super.initState();
    _logFlow('MyApp: initState');
    _initializeApp();
  }

  @override
  void dispose() {
    _deepLinkService?.dispose();
    super.dispose();
  }

  Future<void> _initializeApp() async {
    try {
      _logFlow('MyApp: initializeApp start');
      final fcmManager = ref.read(fcmManagerProvider);
      _logFlow('MyApp: fcmManager resolved');

      // Route user as fast as possible; background tasks run after first page.
      final result = await AppInitializationService(
        ref,
      ).initializeApp(navKey: _navigatorKey);
      _logFlow(
        'MyApp: route selected page=${result.initialPage.runtimeType}, role=${result.userData?['role_name'] ?? result.userData?['role'] ?? 'unknown/guest'}',
      );

      setState(() {
        _appInitResult = result;
        _isInitializing = false;
      });
      _logFlow('MyApp: splash unlocked');

      // Fire-and-forget: FCM + permissions + update check after UI is shown
      unawaited(_postInitTasks(fcmManager, result));
    } catch (e) {
      _logFlow('MyApp: initializeApp failed, fallback to client: $e');
      setState(() {
        _isInitializing = false;
        _appInitResult = AppInitializationResult(
          fcmToken: null,
          initialPage: const ClientHomePage(),
          userData: null,
          isLoading: false,
        );
      });
    }
  }

  Future<void> _postInitTasks(
    FCMManager fcmManager,
    AppInitializationResult result,
  ) async {
    try {
      _logFlow('MyApp: postInit start');
      // Keep these network/IO operations fully off the splash path.
      unawaited(_ensureFirebaseAnonymousSignIn());
      final notificationService = ref.read(notificationServiceProvider);
      await notificationService.initialize();
      _logFlow('MyApp: notification service initialized');
      await fcmManager.initialize();
      _logFlow('MyApp: fcm manager initialized');
      await _checkNotificationPermissionStatus(fcmManager);
      _logFlow('MyApp: notification permission checked = $_permissionStatus');

      if (result.userData != null) {
        final token = await fcmManager.getToken();
        _logFlow('MyApp: fcm token fetched = ${token != null}');
        if (token != null) {
          _sendFcmTokenToServer(token, result.userData!);
        }
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_navigatorKey.currentContext != null) {
          AppInitializationService.checkForUpdatesAfterNavigation(
            _navigatorKey.currentContext!,
            ref,
          );
        }
      });

      // Deep links: handles Instagram story links and other in-app navigation
      _deepLinkService = DeepLinkService(
        ref: ref,
        navigatorKey: _navigatorKey,
      );
      await _deepLinkService!.init();
      _logFlow('MyApp: deep link service initialized');

      _logFlow('MyApp: postInit done');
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
    if (_isInitializing) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFFCFC000),
          body: Center(
            child: Image.asset(
              'assets/images/splash_img.png',
              width: 280,
              height: 280,
            ),
          ),
        ),
      );
    }

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Uniqque',
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        final isArabic = context.locale.languageCode.toLowerCase().startsWith(
          'ar',
        );
        return Directionality(
          textDirection: isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
          child: child ?? const SizedBox.shrink(),
        );
      },
      theme: ThemeData(
        primarySwatch: Colors.deepOrange,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        useMaterial3: true,
        appBarTheme: const AppBarTheme(
          systemOverlayStyle: SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark, // Android
            statusBarBrightness: Brightness.light, // iOS
          ),
        ),
      ),
      locale: context.locale,
      supportedLocales: context.supportedLocales,
      localizationsDelegates: context.localizationDelegates,
      // ✅ CHANGED: Direct to home page (no location wrapper)
      home: _appInitResult!.initialPage,
    );
  }
}
