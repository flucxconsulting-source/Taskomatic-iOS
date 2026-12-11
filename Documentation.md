# Taskomatic v0.1.0 — Technical Documentation

## 1. Setup & Configuration

- **Bundle ID**: `com.okapi.taskomatic`
- **Firebase Project**: `taskomatic-ios-4d42c` (Project Number `425646775505`)
- **Firebase iOS App ID**: `1:425646775505:ios:35e952c158efe273f779f0`
- **URL Schemes (`Taskomatic-iOS/Info.plist`)**:
  - Firebase Encoded App ID Scheme (Microsoft / Firebase Auth OAuth): `app-1-425646775505-ios-35e952c158efe273f779f0`
  - Google Reversed Client ID Scheme (`GoogleSignIn`): `com.googleusercontent.apps.425646775505-hq2akajvd0qfr9425lncn8fiag2rrs1k`
- **OAuth Redirect / Callback**: Handled in `AppDelegate.swift` and `SceneDelegate.swift` via `AuthService.shared.handleOpenURL(_:)`.
- **Secrets Policy**: `.gitignore` excludes `GoogleService-Info*.plist`, `*googleusercontent.com*.plist`, `.env*`, signing keys, `DerivedData/`, and `xcuserdata/`. `AuthService.isPlistValidForTaskomatic()` validates at runtime that the bundled `GoogleService-Info.plist` matches `com.okapi.taskomatic` and has a non-empty `PROJECT_ID` before calling `FirebaseApp.configure()`.

## 2. Architecture & Folder Structure

Taskomatic uses standard UIKit + editable Interface Builder scenes (`Taskomatic-iOS/Views/Base.lproj/Main.storyboard`), where all screens, labels, fields, buttons, switches, sliders, and table views are laid out visually and connected via `@IBOutlet` and `@IBAction`:

| Folder / Component | Responsibility |
| :--- | :--- |
| `Data/Task.swift` | `TaskItem` model, filter/search (`title`, `details`, `scheduledDate`), full completion toggle, daily recurrence day rollover |
| `Data/CumulativeTaskCalculator.swift` | Pure Swift formulas, input validation, `TimeZone`-consistent calendar-day miss derivation |
| `Localization/` | `Localization.swift`, `en.lproj/Localizable.strings`, `es.lproj/Localizable.strings` |
| `Services/AuthService.swift` | Email/Password, Google (`GIDSignIn`), Microsoft (`OAuthProvider("microsoft.com")`), sign-out, ID token refresh |
| `Services/APIService.swift` | Firestore REST API client via `URLSession` + `Codable` |
| `Services/DeviceService.swift` | `UserNotifications`, `UIScreen.brightness` restore, `AVCaptureDevice` torch + Simulator preview |
| `ViewControllers/` | `LoginViewController`, `MainTabBarController`, `TaskListViewController`, `TaskEditViewController`, `DeviceControlsViewController`, `SettingsViewController` |
| `Views/Base.lproj/` | `LaunchScreen.storyboard`, `Main.storyboard` (all screens editable visually in Interface Builder) |

### Firestore REST Endpoints (`Services/APIService.swift`)

Base URL (dynamically resolved from `FirebaseApp.app()?.options.projectID`, defaulting to `taskomatic-ios-4d42c`):
`https://firestore.googleapis.com/v1/projects/taskomatic-ios-4d42c/databases/(default)/documents`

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
    // Only authenticated users may access their own tasks collection.
    match /users/{uid}/tasks/{taskId} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }

    // Deny all other documents and cross-account paths by default.
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

## 3. Cumulative Task Calculations

Implemented in `Data/CumulativeTaskCalculator.swift` using `Double` quantities, integer missed days $n \ge 0$, decimal rate $p \ge 0$, and optional cap $\text{max} \ge B$:

- **Normal**: $\text{target} = B$
- **Cumulative**: $\text{target} = B \times (1 + n)$
- **Percentage**: $\text{target} = B \times (1 + p \times n)$
- **Optional Cap**: If `maxQuantity` is set ($\ge B$), returns $\min(\text{target}, \text{maxQuantity})$.
- **Missed-Day Derivation**: Computed deterministically via `Calendar(identifier: .gregorian)` `startOfDay(for:)` between `scheduledDate` and `referenceDate` in an explicit `TimeZone`. Completing a task sets `isCompleted = true` (no partial completion) and resets $n = 0$.
- **Daily Recurrence**: On a new calendar day after `completedAt`, `TaskItem.reconciledForNewDay` advances `scheduledDate` to the next day (preserving scheduled time) and resets `isCompleted = false`. Because $n$ is derived from stored dates rather than incremented counters, relaunching or opening on a second device never double-counts.

## 4. Three iPhone Functions (`Services/DeviceService.swift`)

1. **Notifications (`UserNotifications`)**: Requests permission, schedules per-task local reminders (one-shot or daily calendar trigger), and provides a 2-second test notification button.
2. **Screen Brightness (`UIKit`)**: Captures the initial `UIScreen.brightness` on the active `UIWindowScene`, adjusts via slider, and provides explicit restore. On Simulator, displays a notice that only the in-memory UIKit value changes.
3. **Flashlight (`AVFoundation`)**: Checks `AVCaptureDevice.default(for: .video)` capability (`hasTorch`, `isTorchAvailable`, `isTorchModeSupported(.on)`). On Simulator or devices without a torch, switches into an explicitly labeled **Simulator Preview** state without claiming physical hardware was controlled.
4. **Focus Session Lifecycle**: Swipe-to-start focus on a task or use the Focus Session buttons in the Device tab; ending the session, entering background, signing out, or terminating the app restores original brightness and turns the torch off.

## 5. Known Limitations

- Simulator lacks physical LED flash hardware (`AVCaptureDevice` torch) and physical display backlight; Simulator UI explicitly labels these as previews.
- Google Sign-In and Microsoft OAuth interactive browser flows require manual user credentials in Simulator (`ASWebAuthenticationSession` / Google Sign-In sheet).

## 6. Future Roadmap

- Offline task cache / optimistic queue for flaky networks.
- Custom weekly recurrence schedules and task categories/tags.
- Apple Watch / WidgetKit companion summary (out of scope for v0.1.0).
