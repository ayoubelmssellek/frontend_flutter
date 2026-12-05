# iOS build handoff

## Role split
- **Coding AI:** owns app code, commits, pushes to GitHub.
- **Build AI (VPS/Mac):** pulls, builds IPA / Xcode / TestFlight, fixes iOS build/runtime issues that only show up here.

Do **not** hard-reset away uncommitted iOS build fixes without checking this note first.

## Fixes that must stay

### 1) White Google Map on TestFlight
Tiles blank, blue location dot can still work. Simulator can look fine.

- Cause: Google Maps iOS SDK **8.4** (OpenGL) built with Xcode 26 / iOS 26 SDK.
- Keep in repo:
  - `ios/Podfile`
    - `platform :ios, '16.0'`
    - `pod 'GoogleMaps', '10.15.0'`
    - `pod 'Google-Maps-iOS-Utils', '6.1.3'`
  - `ios/Runner.xcodeproj/project.pbxproj` → `IPHONEOS_DEPLOYMENT_TARGET = 16.0`
  - `ios/Runner/AppDelegate.swift` → `GMSServices.provideAPIKey(...)` before Firebase, from Info.plist `GMSApiKey`
  - Commit updated `ios/Podfile.lock` after pod updates
- Do **not** drop Maps back to 8.4.
- Verify on a real device / TestFlight, not only Simulator.

### 2) Simulator install: missing extension bundleVersion
Error: `bundleVersion must be set` / `Invalid placeholder attributes` for `ImageNotificationService.appex`.

- Keep:
  - ImageNotificationService Debug/Release/Profile configs include `Generated.xcconfig`
  - `CURRENT_PROJECT_VERSION = "$(FLUTTER_BUILD_NUMBER)"`
  - `MARKETING_VERSION = "$(FLUTTER_BUILD_NAME)"`
  - `ios/ImageNotificationService/Info.plist` has explicit version/build when hardcoded
- When bumping app version for TestFlight, bump the extension Info.plist too if versions are hardcoded there.

### 3) Missing iOS status bar
- `ios/Runner/Info.plist` → `UIStatusBarHidden = false`
- `lib/main.dart` → keep status bar enabled (`SystemUiMode.edgeToEdge` + dark icons)
- `pubspec.yaml` `flutter_native_splash` → `fullscreen: false`
  - `fullscreen: true` can hide the status bar again after splash regeneration

## Build rules on this machine
```bash
flutter build ipa --release --build-name=X.Y.Z --build-number=N --export-options-plist=ios/ExportOptions.plist
```

- Build number must be higher than the last TestFlight upload.
- Extension version/build must match the app.
- System disk can fill up; DerivedData / CocoaPods cache may need `/Volumes/Macintosh_HD/...`.

## Coding AI push checklist
1. Keep Maps 10.15 / iOS 16 pins.
2. Keep notification extension versioning fix.
3. Keep status bar visible settings.
4. If changing `pubspec.yaml` version, update extension Info.plist when hardcoded.
5. Push to the agreed branch.
6. Tell the build AI: version name, build number, and what to verify.
