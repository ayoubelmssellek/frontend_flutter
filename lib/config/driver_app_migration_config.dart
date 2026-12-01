import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Client-app gate for the dedicated Driver app (`com.oramadev.uniqque.driver`).
///
/// ## TEMPORARY (Nov 2026): driver features back in the client app
/// Play rejected the driver update (not enough closed-testing testers).
/// Until that listing is accepted:
/// - Keep `DRIVER_APP_MIGRATION_ENABLED=false` in `.env`
/// - Drivers/admins use in-app delivery UI under `lib/pages/delivery/`
///
/// ## REMOVE LATER (one switch — after driver Play is live)
/// 1. Set `DRIVER_APP_MIGRATION_ENABLED=true` in `.env`
/// 2. Delete folder `lib/pages/delivery/`
/// 3. Delete `lib/pages/auth/DeliveryDriverRegisterPage.dart`
/// 4. Delete `lib/pages/welcome/driver_access_denied_page.dart`
/// 5. Delete `lib/services/delivery/delivery_orders_bootstrap.dart`
/// 6. Delete `lib/config/role_home_router.dart`
/// 7. Point `main.dart` / `token_expired_page.dart` back to client-only home
/// 8. Bump `versionCode` / ship client
///
/// All login / init / verify / notification gates read [isEnabled] only.
class DriverAppMigrationConfig {
  DriverAppMigrationConfig._();

  static const String androidPackageId = 'com.oramadev.uniqque.driver';

  /// `true` = force drivers to the dedicated app (download dialog).
  /// `false` = TEMP: allow in-app driver/admin homes in this client build.
  static bool get isEnabled {
    final raw = dotenv.env['DRIVER_APP_MIGRATION_ENABLED']?.trim().toLowerCase();
    if (raw == null || raw.isEmpty) return true;
    return raw == '1' || raw == 'true' || raw == 'yes';
  }

  /// Inverse of [isEnabled] — in-app driver UI is allowed.
  static bool get allowsInAppDriver => !isEnabled;

  static String get playStoreUrl {
    final fromEnv = dotenv.env['DRIVER_APP_PLAY_STORE_URL']?.trim() ?? '';
    if (fromEnv.isNotEmpty) return fromEnv;
    return 'https://play.google.com/store/apps/details?id=$androidPackageId';
  }

  /// Empty until the iOS listing is live — the UI hides the App Store button.
  static String get appStoreUrl =>
      dotenv.env['DRIVER_APP_APP_STORE_URL']?.trim() ?? '';

  static bool promptAfterStart = false;

  static bool isDriverSideRole(String? role) {
    switch (role?.toLowerCase().trim()) {
      case 'delivery_driver':
      case 'delivery_man':
      case 'delivery':
      case 'delivery_admin':
      case 'admin_delivery_driver':
      case 'driver_admin':
        return true;
      default:
        return false;
    }
  }

  /// Do not register this (client) app's FCM token for driver/admin accounts
  /// while migration is on — it would overwrite the dedicated driver-app token.
  static bool shouldSkipClientFcmRegistration(String? role) {
    return isEnabled && isDriverSideRole(role);
  }
}
