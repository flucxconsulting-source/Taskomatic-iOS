//
//  AuthService.swift
//  Taskomatic-iOS
//
//  Handles Firebase Email/Password, Google Sign-In, Microsoft OAuth,
//  persistent sessions, ID token refresh, and sign-out.
//

import AuthenticationServices
import FirebaseAuth
import FirebaseCore
import Foundation
import GoogleSignIn
import UIKit

/// Typed errors surfaced to ViewControllers with localized descriptions.
enum AuthServiceError: LocalizedError {
    case firebaseNotConfigured
    case googleClientIDMissing
    case missingGoogleToken
    case cancelled
    case notSignedIn
    case custom(String)

    var errorDescription: String? {
        switch self {
        case .firebaseNotConfigured:
            return L("auth.notConfigured")
        case .googleClientIDMissing:
            return L("auth.googleNotConfigured")
        case .missingGoogleToken:
            return L("auth.missingFields")
        case .cancelled:
            return L("auth.cancelled")
        case .notSignedIn:
            return L("api.notAuthenticated")
        case .custom(let message):
            return message
        }
    }
}

/// Protocol so APIService can request tokens and be unit tested with a mock.
nonisolated protocol AuthTokenProviding: Sendable {
    func currentUserID() async -> String?
    func idToken(forcingRefresh: Bool) async throws -> String
}

/// Central authentication manager wrapping FirebaseAuth and GoogleSignIn.
final class AuthService: AuthTokenProviding {
    static let shared = AuthService()

    static let expectedBundleID = "com.okapi.taskomatic"
    static let defaultProjectID = "taskomatic-ios-4d42c"
    static let defaultEncodedAppIDScheme = "app-1-425646775505-ios-35e952c158efe273f779f0"

    private init() {}

    /// Verifies GoogleService-Info.plist exists and matches com.okapi.taskomatic.
    static func isPlistValidForTaskomatic() -> Bool {
        guard let path = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
              let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
              let projectID = dict["PROJECT_ID"] as? String, !projectID.isEmpty,
              let bundleID = dict["BUNDLE_ID"] as? String else {
            return false
        }
        return bundleID == expectedBundleID
    }

    /// Configures Firebase if the valid Taskomatic plist is present in the bundle.
    static func configureFirebaseIfAvailable() {
        guard FirebaseApp.app() == nil else { return }
        guard isPlistValidForTaskomatic() else { return }
        FirebaseApp.configure()
    }

    var isFirebaseConfigured: Bool {
        FirebaseApp.app() != nil
    }

    /// Encoded Firebase App ID URL scheme (`app-1-<num>-ios-<hash>`) derived from configured Firebase options.
    var activeEncodedAppIDScheme: String {
        guard let googleAppID = FirebaseApp.app()?.options.googleAppID, !googleAppID.isEmpty else {
            return Self.defaultEncodedAppIDScheme
        }
        return "app-" + googleAppID.replacingOccurrences(of: ":", with: "-")
    }

    var currentUser: User? {
        guard isFirebaseConfigured else { return nil }
        return Auth.auth().currentUser
    }

    var currentUserEmail: String? {
        currentUser?.email
    }

    var currentProviderName: String {
        guard let providerID = currentUser?.providerData.first?.providerID else {
            return "Firebase"
        }
        switch providerID {
        case "google.com": return "Google"
        case "microsoft.com": return "Microsoft"
        case "password": return "Email/Password"
        default: return providerID
        }
    }

    nonisolated func currentUserID() async -> String? {
        await MainActor.run {
            self.currentUser?.uid
        }
    }

    nonisolated func idToken(forcingRefresh: Bool) async throws -> String {
        let user: User? = await MainActor.run {
            self.currentUser
        }
        guard let user else {
            throw AuthServiceError.notSignedIn
        }
        return try await user.getIDToken(forcingRefresh: forcingRefresh)
    }

    // MARK: - Email / Password

    func signIn(email: String, password: String) async throws {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }
        try await Auth.auth().signIn(withEmail: email, password: password)
    }

    func register(email: String, password: String) async throws {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }
        try await Auth.auth().createUser(withEmail: email, password: password)
    }

    func sendPasswordReset(email: String) async throws {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }
        try await Auth.auth().sendPasswordReset(withEmail: email)
    }

    // MARK: - Google Sign-In

    func signInWithGoogle(presenting viewController: UIViewController) async throws {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }
        guard let clientID = FirebaseApp.app()?.options.clientID, !clientID.isEmpty else {
            throw AuthServiceError.googleClientIDMissing
        }

        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)

        let signInResult: GIDSignInResult
        do {
            signInResult = try await GIDSignIn.sharedInstance.signIn(withPresenting: viewController)
        } catch let error as NSError {
            if error.domain == kGIDSignInErrorDomain,
               error.code == GIDSignInError.canceled.rawValue {
                throw AuthServiceError.cancelled
            }
            throw error
        }

        guard let idToken = signInResult.user.idToken?.tokenString else {
            throw AuthServiceError.missingGoogleToken
        }

        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken,
            accessToken: signInResult.user.accessToken.tokenString
        )
        try await Auth.auth().signIn(with: credential)
    }

    // MARK: - Microsoft OAuth

    func signInWithMicrosoft() async throws {
        guard isFirebaseConfigured else { throw AuthServiceError.firebaseNotConfigured }
        let scheme = activeEncodedAppIDScheme
        guard Self.hasRegisteredURLScheme(scheme) else {
            throw AuthServiceError.custom("Missing URL scheme \(scheme) in Info.plist.")
        }

        let provider = OAuthProvider(providerID: "microsoft.com")
        provider.scopes = ["openid", "profile", "email"]
        provider.customParameters = ["prompt": "select_account"]

        let credential: AuthCredential = try await withCheckedThrowingContinuation { continuation in
            provider.getCredentialWith(nil) { credential, error in
                if let error = error as NSError? {
                    if Self.isCancellationError(error) {
                        continuation.resume(throwing: AuthServiceError.cancelled)
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                guard let credential else {
                    continuation.resume(throwing: AuthServiceError.cancelled)
                    return
                }
                continuation.resume(returning: credential)
            }
        }

        try await Auth.auth().signIn(with: credential)
    }

    // MARK: - Sign Out & URL Handling

    func signOut() throws {
        if isFirebaseConfigured {
            try Auth.auth().signOut()
        }
        GIDSignIn.sharedInstance.signOut()
    }

    func handleOpenURL(_ url: URL) -> Bool {
        if GIDSignIn.sharedInstance.handle(url) {
            return true
        }
        if isFirebaseConfigured && Auth.auth().canHandle(url) {
            return true
        }
        return false
    }

    // MARK: - Helpers

    static func friendlyMessage(for error: Error) -> String {
        if let authError = error as? AuthServiceError {
            return authError.localizedDescription
        }
        let nsError = error as NSError
        if isCancellationError(nsError) {
            return L("auth.cancelled")
        }
        return error.localizedDescription
    }

    private static func isCancellationError(_ error: NSError) -> Bool {
        if error.domain == ASWebAuthenticationSessionError.errorDomain,
           error.code == ASWebAuthenticationSessionError.canceledLogin.rawValue {
            return true
        }
        if error.domain == AuthErrorDomain,
           error.code == AuthErrorCode.webContextCancelled.rawValue {
            return true
        }
        if error.domain == kGIDSignInErrorDomain,
           error.code == GIDSignInError.canceled.rawValue {
            return true
        }
        return false
    }

    private static func hasRegisteredURLScheme(_ scheme: String) -> Bool {
        guard let urlTypes = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] else {
            return false
        }
        let target = scheme.lowercased()
        for entry in urlTypes {
            if let schemes = entry["CFBundleURLSchemes"] as? [String],
               schemes.contains(where: { $0.lowercased() == target }) {
                return true
            }
        }
        return false
    }
}
