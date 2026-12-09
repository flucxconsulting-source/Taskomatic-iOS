# Taskomatic iOS (`v0.1.0`)

Taskomatic is a beginner-friendly iPhone UIKit training app for daily and cumulative tasks, backed by Firebase Authentication and the Firestore REST API.

## Project Setup

1. **Repository & Xcode Project**
   - Bundle Identifier: `com.okapi.taskomatic`
   - Deployment Target: `iOS 17.0`
   - Storyboards: `Taskomatic-iOS/Base.lproj/Main.storyboard` and `Taskomatic-iOS/Base.lproj/LaunchScreen.storyboard`
   - Swift Package Manager dependencies: `FirebaseAuth` (`12.19.3+`) and `GoogleSignIn` (`10.1.0+`)
   - Localization: English (`en`) and Spanish (`es`) via `Localizable.strings`
   - Unit Tests: `Taskomatic-iOSTests` (`XCTest`)

2. **Firebase Configuration (Not Tracked in Git)**
   - Firebase Project ID: `taskomatic-ios-4d42c` (iOS App ID `1:425646775505:ios:35e952c158efe273f779f0`, bundle `com.okapi.taskomatic`).
   - Place `GoogleService-Info.plist` in `Taskomatic-iOS/GoogleService-Info.plist` (ignored by `.gitignore`).
   - Registered Firebase Encoded App ID URL scheme in `Taskomatic-iOS/Info.plist`: `app-1-425646775505-ios-35e952c158efe273f779f0`.
   - When enabling **Google Sign-In** in Firebase Console, download the updated `GoogleService-Info.plist` containing `CLIENT_ID` and `REVERSED_CLIENT_ID`, and add `REVERSED_CLIENT_ID` to `CFBundleURLSchemes` in `Taskomatic-iOS/Info.plist`.

3. **Firestore Security Rules**
   - Rules live in [`firestore.rules`](firestore.rules), [`firebase.json`](firebase.json), and [`.firebaserc`](.firebaserc).
   - Authenticated users can only read and write `users/{uid}/tasks/{taskId}` where `request.auth.uid == uid`; all other paths are denied.
   - Deploy from CLI once authenticated (`firebase login`):
     ```bash
     firebase deploy --only firestore:rules --project taskomatic-ios-4d42c
     ```
   - Or paste the contents of `firestore.rules` into **Firebase Console → Firestore Database → Rules → Publish**.

## Architecture Overview

- [`Task.swift`](Taskomatic-iOS/Taskomatic-iOS/Task.swift): `TaskItem` `Codable` model, search (`title`, `description`, `scheduledDate`), pending/completed/all filtering, full completion toggle, and next-day daily recurrence reconciliation.
- [`CumulativeTaskCalculator.swift`](Taskomatic-iOS/Taskomatic-iOS/CumulativeTaskCalculator.swift): Pure Swift calculation engine for `.normal`, `.cumulative`, and `.percentage` tasks with optional cap `max >= B` and deterministic calendar-day missed-day derivation.
- [`AuthService.swift`](Taskomatic-iOS/Taskomatic-iOS/AuthService.swift): Email/Password sign-in, registration, password reset, Google Sign-In (`GIDSignIn`), Microsoft OAuth (`OAuthProvider("microsoft.com")`), URL callbacks, and ID token refresh.
- [`APIService.swift`](Taskomatic-iOS/Taskomatic-iOS/APIService.swift): `URLSession` + `Codable` Firestore REST client (`GET`/`POST`/`PATCH`/`DELETE`) targeting `https://firestore.googleapis.com/v1/projects/taskomatic-ios-4d42c/databases/(default)/documents` with automatic 401 token refresh retry.
- [`DeviceService.swift`](Taskomatic-iOS/Taskomatic-iOS/DeviceService.swift): `UserNotifications` reminders/test alert, UIKit screen brightness slider & restore, and `AVFoundation` torch toggle with explicit Simulator preview fallback.
- View Controllers: `LoginViewController`, `MainTabBarController`, `TaskListViewController`, `TaskEditViewController`, `DeviceControlsViewController`, `SettingsViewController`, and `CalculatorDemoViewController`.

## Running Tests

```bash
xcodebuild test -project Taskomatic-iOS.xcodeproj -scheme Taskomatic-iOS -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

See [`Documentation.md`](Documentation.md) for detailed API notes, formulas, device control behavior, test results, known limitations, and the roadmap.
