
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
    if let mapsApiKey = Bundle.main.object(forInfoDictionaryKey: "GMSApiKey") as? String,
       !mapsApiKey.isEmpty {
      GMSServices.provideAPIKey(mapsApiKey)
    }

    // Firebase init
    FirebaseApp.configure()
    
    // FCM & APNS delegates
    Messaging.messaging().delegate = self
    UNUserNotificationCenter.current().delegate = self
    
    // طلب الإذن من iOS
    UNUserNotificationCenter.current().requestAuthorization(
      options: [.alert, .badge, .sound]
    ) { granted, error in
      print("Permission granted: \(granted)")
    }
    
    application.registerForRemoteNotifications()
    GeneratedPluginRegistrant.register(with: self)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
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
    Auth.auth().setAPNSToken(deviceToken, type: .unknown)
    
    Messaging.messaging().apnsToken = deviceToken
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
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
