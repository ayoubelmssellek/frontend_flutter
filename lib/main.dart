// ignore_for_file: empty_catches

import 'dart:io' show Platform;
import 'package:firebase_messaging/firebase_messaging.dart';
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
import 'package:food_app/widgets/main_file_widgets/fcm_manager.dart';
import 'package:firebase_auth/firebase_auth.dart';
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

  // Force dark status bar icons (black) on iOS and Android globally
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark, // Android
      statusBarBrightness: Brightness.light, // iOS
    ),
  );
  await dotenv.load(fileName: ".env");

  // 2. Validate Google Maps is configured
  if (!GoogleMapsConfig.isConfigured) {
    throw Exception('❌ Google Maps API key not configured!');
  }

  // 3. Initialize Service Areas
  await ServiceAreasConfig.initialize();

  // 4. Initialize Location Service
  await LocationService().initialize();

  // 5. Initialize EasyLocalization
  await EasyLocalization.ensureInitialized();

  // 6. Load saved locale
  final prefs = await SharedPreferences.getInstance();
  final String? savedLangCode = prefs.getString('locale');
  final Locale startLocale = savedLangCode != null
      ? Locale(savedLangCode)
      : const Locale('ar');

  // 7. Initialize Firebase
  try {
    await Firebase.initializeApp();
    // Sign in anonymously so Firebase Realtime Database rules (auth != null) allow
    // tracking writes. This creates a silent ghost user — the app user sees nothing.
    if (FirebaseAuth.instance.currentUser == null) {
      await FirebaseAuth.instance.signInAnonymously();
    }
  } catch (e) {}

  // 8. Initialize API Client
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

class _MyAppState extends ConsumerState<MyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  AppInitializationResult? _appInitResult;
  bool _isInitializing = true;
  bool _notificationsEnabled = false;
  String _permissionStatus = 'Checking...';

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    try {
      await Future.delayed(const Duration(milliseconds: 500));

      // 1. Initialize Notification Service
      final notificationService = ref.read(notificationServiceProvider);
      await notificationService.initialize();

      // 2. Initialize FCM Manager
      final fcmManager = ref.read(fcmManagerProvider);
      await fcmManager.initialize();

      // 3. Check notification permission status
      await _checkNotificationPermissionStatus(fcmManager);

      // 4. Initialize App Service
      final appInitService = AppInitializationService(ref);
      final result = await appInitService.initializeApp(navKey: _navigatorKey);

      setState(() {
        _appInitResult = result;
        _isInitializing = false;
      });

      // 5. Check for updates AFTER page is loaded
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_navigatorKey.currentContext != null) {
          AppInitializationService.checkForUpdatesAfterNavigation(
            _navigatorKey.currentContext!,
            ref,
          );
        }
      });

      // 6. Send FCM token to server if user is logged in
      if (result.userData != null) {
        final token = await fcmManager.getToken();
        if (token != null) {
          _sendFcmTokenToServer(token, result.userData!);
        }
      }
    } catch (e) {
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
