
import UIKit
import Flutter
import FirebaseCore
import FirebaseMessaging
import FirebaseAuth  // ← ADD THIS
import UserNotifications
import GoogleMaps

@main
@objc class AppDelegate: FlutterAppDelegate, MessagingDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Must run before Firebase and before any map view is created.
    // A missed key leaves the map view up (blue dot, gestures) with no tiles.
    let mapsApiKey = (Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if mapsApiKey.isEmpty {
      NSLog("GMSApiKey missing from Info.plist; Google Map tiles will not load")
    } else if !GMSServices.provideAPIKey(mapsApiKey) {
      NSLog("GMSServices.provideAPIKey rejected the Maps key")
    }

    // Firebase init
    FirebaseApp.configure()
    
    // FCM & APNS delegates
    Messaging.messaging().delegate = self
    UNUserNotificationCenter.current().delegate = self
    
    // Ask first, then register. Registering before the user answers
    // leaves iOS without an APNs token, so FCM pushes never arrive.
    UNUserNotificationCenter.current().requestAuthorization(
      options: [.alert, .badge, .sound]
    ) { granted, error in
      if let error = error {
        NSLog("Notification permission error: \(error.localizedDescription)")
      }
      NSLog("Notification permission granted=\(granted)")
      DispatchQueue.main.async {
        application.registerForRemoteNotifications()
      }
    }
    GeneratedPluginRegistrant.register(with: self)
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(
        name: "com.oramadev.uniqque/maps_key",
        binaryMessenger: controller.binaryMessenger
      )
      channel.setMethodCallHandler { call, result in
        if call.method != "identity" {
          result(FlutterMethodNotImplemented)
          return
        }
        let key = (Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String)?
          .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let bundle = Bundle.main.bundleIdentifier ?? ""
        result(["key": key, "bundle": bundle])
      }
    }
    return launched
  }
  
  // الحصول على FCM token كل مرة يتجدد
  func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
  }
  
  // Required for iOS 10+
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    // ← ADD THIS FOR FIREBASE AUTH
    NSLog("APNs token received (\(deviceToken.count) bytes)")
    Auth.auth().setAPNSToken(deviceToken, type: .unknown)
    
    Messaging.messaging().apnsToken = deviceToken
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    NSLog("APNs registration failed: \(error.localizedDescription)")
    super.application(application, didFailToRegisterForRemoteNotificationsWithError: error)
  }
  
  // ← ADD THIS METHOD FOR FIREBASE AUTH
  override func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable : Any],
    fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
  ) {
    if Auth.auth().canHandleNotification(userInfo) {
      completionHandler(.noData)
      return
    }
    super.application(application, didReceiveRemoteNotification: userInfo, fetchCompletionHandler: completionHandler)
  }
}
