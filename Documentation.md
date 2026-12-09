# Taskomatic v0.1.0 — Technical Documentation

## 1. Setup & Configuration

- **Bundle ID**: `com.okapi.taskomatic`
- **Firebase Project**: `taskomatic-ios` (Project Number `175571988215`)
- **Firebase iOS App ID**: `1:175571988215:ios:80544e58202d9dfa40adf2`
- **Firebase Encoded App ID URL Scheme**: `app-1-175571988215-ios-80544e58202d9dfa40adf2` (configured in `Taskomatic-iOS/Info.plist`)
- **OAuth Redirect / Callback**: Handled in `AppDelegate.application(_:open:options:)`, `SceneDelegate.scene(_:openURLContexts:)`, and `SceneDelegate.scene(_:willConnectTo:options:)` via `AuthService.shared.handleOpenURL(_:)`.
- **Secrets Policy**: `.gitignore` excludes `GoogleService-Info*.plist`, `*googleusercontent.com*.plist`, `.env*`, signing keys, `DerivedData/`, and `xcuserdata/`. `AuthService.isPlistValidForTaskomatic()` validates at runtime that any bundled `GoogleService-Info.plist` matches `taskomatic-ios` and `com.okapi.taskomatic` before calling `FirebaseApp.configure()`.

## 2. Architecture & Firestore REST API

Taskomatic uses standard UIKit + Storyboard scenes (`Main.storyboard`) and simple service singletons:

| Component | Responsibility |
| :--- | :--- |
| `Task.swift` | `TaskItem` model, filter/search (`title`, `details`, `scheduledDate`), full completion toggle, daily recurrence day rollover |
| `CumulativeTaskCalculator.swift` | Pure Swift formulas, input validation, `TimeZone`-consistent calendar-day miss derivation |
| `AuthService.swift` | Email/Password, Google (`GIDSignIn`), Microsoft (`OAuthProvider("microsoft.com")`), sign-out, ID token refresh |
| `APIService.swift` | Firestore REST API client via `URLSession` + `Codable` |
| `DeviceService.swift` | `UserNotifications`, `UIScreen.brightness` restore, `AVCaptureDevice` torch + Simulator preview |
| View Controllers | `LoginViewController`, `MainTabBarController`, `TaskListViewController`, `TaskEditViewController`, `DeviceControlsViewController`, `SettingsViewController`, `CalculatorDemoViewController` |

### Firestore REST Endpoints (`APIService.swift`)

Base URL:
`https://firestore.googleapis.com/v1/projects/taskomatic-ios/databases/(default)/documents`

All requests attach `Authorization: Bearer <Firebase ID Token>`. On HTTP `401`, `APIService` forces a Firebase ID token refresh once and retries.

| Operation | HTTP Method & Path | Notes |
| :--- | :--- | :--- |
| List tasks | `GET /users/{uid}/tasks` | Empty `{}` response maps safely to `[]` |
| Create task | `POST /users/{uid}/tasks?documentId={task.id}` | Typed Firestore `fields` JSON payload |
| Update / Complete task | `PATCH /users/{uid}/tasks/{task.id}` | Updates fields including `isCompleted`, `completedAt`, `scheduledDate` |
| Delete task | `DELETE /users/{uid}/tasks/{task.id}` | Removes user task document |

### Firestore Rules (`firestore.rules`)

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid}/tasks/{taskId} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

## 3. Cumulative Task Calculations

Implemented in `CumulativeTaskCalculator.swift` using `Double` quantities, integer missed days $n \ge 0$, decimal rate $p \ge 0$, and optional cap $\text{max} \ge B$:

- **Normal**: $\text{target} = B$
- **Cumulative**: $\text{target} = B \times (1 + n)$
- **Percentage**: $\text{target} = B \times (1 + p \times n)$
- **Optional Cap**: If `maxQuantity` is set ($ \ge B $), returns $\min(\text{target}, \text{maxQuantity})$.
- **Missed-Day Derivation**: Computed deterministically via `Calendar(identifier: .gregorian)` `startOfDay(for:)` between `scheduledDate` and `referenceDate` in an explicit `TimeZone`. Completing a task sets `isCompleted = true` (no partial completion) and resets $n = 0$.
- **Daily Recurrence**: On a new calendar day after `completedAt`, `TaskItem.reconciledForNewDay` advances `scheduledDate` to the next day (preserving scheduled time) and resets `isCompleted = false`. Because $n$ is derived from stored dates rather than incremented counters, relaunching or opening on a second device never double-counts.

### Isolated Missed-Day Simulator Demo

Accessible from the Tasks toolbar (`Demo`) or Settings (`Open Missed-Day Simulator Demo`), `CalculatorDemoViewController` lets the user step $n$ from `0` to `30` and simulate completion without touching the system clock or Firestore data.

## 4. Three iPhone Functions (`DeviceService.swift`)

1. **Notifications (`UserNotifications`)**: Requests permission, schedules per-task local reminders (one-shot or daily calendar trigger), and provides a 2-second test notification button.
2. **Screen Brightness (`UIKit`)**: Captures the initial `UIScreen.brightness` on the active `UIWindowScene`, adjusts via slider, and provides explicit restore. On Simulator, displays a notice that only the in-memory UIKit value changes.
3. **Flashlight (`AVFoundation`)**: Checks `AVCaptureDevice.default(for: .video)` capability (`hasTorch`, `isTorchAvailable`, `isTorchModeSupported(.on)`). On Simulator or devices without a torch, switches into an explicitly labeled **Simulator Preview** state without claiming physical hardware was controlled.
4. **Focus Session Lifecycle**: Swipe-to-start focus on a task or use the Focus Session buttons in the Device tab; ending the session, entering background, signing out, or terminating the app restores original brightness and turns the torch off.

## 5. Test Results

| Area | Status | Notes |
| :--- | :--- | :--- |
| `xcodebuild` Build & Link (App + Tests) | **PASS** | Built `Taskomatic-iOS` and `Taskomatic-iOSTests` with `FirebaseAuth` and `GoogleSignIn` SPM packages |
| Unit Tests (`Taskomatic_iOSTests` — 12 tests) | **PASS** | Calculator (€1/3 misses = €4, 30m@50%/1 miss = 45, 4 misses = 90 capped at 60), validation errors, calendar-day derivation & no double-count, recurrence rollover, search/filter, `APIService` mock CRUD + empty `{}` + 401 refresh + 403 error, Simulator torch preview/restore, EN/ES localization key parity |
| Live Email / Google / Microsoft Login | **BLOCKED** | Missing `GoogleService-Info.plist` for `taskomatic-ios` (`com.okapi.taskomatic`) and `REVERSED_CLIENT_ID`; `~/Downloads/GoogleService-Info.plist` belongs to `login-ios-3d1c3` (`com.example.LoginApp`) |
| Live Cloud CRUD / Cross-Account Isolation / 2nd Simulator | **BLOCKED** | Blocked pending valid `GoogleService-Info.plist` and live Firebase Auth session |
| Firestore Rules Deployment (`taskomatic-ios`) | **BLOCKED** | Local Firebase CLI has no authenticated session (`firebase login` required for `flucx.consulting@gmail.com`) |

## 6. Known Limitations

- Simulator lacks physical LED flash hardware (`AVCaptureDevice` torch) and physical display backlight; Simulator UI explicitly labels these as previews.
- `GoogleService-Info.plist` for `taskomatic-ios` must be supplied locally before live Firebase Authentication, Google Sign-In, Microsoft OAuth, or live Firestore API calls can execute.
- `firestore.rules` syntax and behavior should be validated via Firebase Emulator / Console Rules Playground once Firebase CLI is authenticated.

## 7. Future Roadmap

- Add XCUITest end-to-end flows once `GoogleService-Info.plist` and test credentials are provisioned.
- Offline task cache / optimistic queue for flaky networks.
- Custom weekly recurrence schedules and task categories/tags.
- Apple Watch / WidgetKit companion summary (out of scope for v0.1.0).
