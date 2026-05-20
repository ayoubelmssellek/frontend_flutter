import 'package:geolocator/geolocator.dart';
import 'package:food_app/services/location/location_permission_handler.dart';

/// Client live map: enabled when disclosure is accepted and location is allowed.
class DriverLiveTrackingPreferences {
  DriverLiveTrackingPreferences._();

  /// Live map for the customer: disclosure accepted + location permission.
  static Future<bool> canShareWithClient() async {
    if (!await LocationPermissionHandler()
        .hasDriverBackgroundDisclosureAccepted()) {
      return false;
    }
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }
}
