//
//  SceneDelegate.swift
//  Taskomatic-iOS
//
//  Handles OAuth callback URLs, persistent Firebase session routing,
//  and restores brightness/torch state when leaving foreground.
//

import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {

    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        if let urlContext = connectionOptions.urlContexts.first {
            _ = AuthService.shared.handleOpenURL(urlContext.url)
        }

        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let rootVC: UIViewController
        if AuthService.shared.currentUser != nil {
            rootVC = storyboard.instantiateViewController(withIdentifier: "MainTabBarController")
        } else {
            rootVC = storyboard.instantiateViewController(withIdentifier: "LoginViewController")
        }

        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = rootVC
        window.makeKeyAndVisible()
        self.window = window
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        for context in URLContexts {
            _ = AuthService.shared.handleOpenURL(context.url)
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        DeviceService.shared.endFocusSessionAndRestore()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        if DeviceService.shared.isFocusSessionActive {
            DeviceService.shared.endFocusSessionAndRestore()
        }
    }

    /// Switches root view controller smoothly after sign-in or sign-out.
    static func setRootViewController(storyboardID: String) {
        guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
              let delegate = scene.delegate as? SceneDelegate,
              let window = delegate.window else {
            return
        }
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let vc = storyboard.instantiateViewController(withIdentifier: storyboardID)
        window.rootViewController = vc
        UIView.transition(with: window, duration: 0.25, options: .transitionCrossDissolve, animations: nil)
    }
}
