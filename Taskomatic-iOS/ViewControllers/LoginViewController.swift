//
//  LoginViewController.swift
//  Taskomatic-iOS
//
//  Handles Email/Password Sign In & Registration, Password Reset,
//  Google Sign-In, and Microsoft OAuth via FirebaseAuth.
//  UI layout and controls are defined visually in Main.storyboard.
//

import UIKit

class LoginViewController: UIViewController {

    @IBOutlet weak var scrollView: UIScrollView!
    @IBOutlet weak var stackView: UIStackView!
    @IBOutlet weak var titleLabel: UILabel!
    @IBOutlet weak var subtitleLabel: UILabel!
    @IBOutlet weak var configWarningLabel: UILabel!
    @IBOutlet weak var modeSegment: UISegmentedControl!
    @IBOutlet weak var emailField: UITextField!
    @IBOutlet weak var passwordField: UITextField!
    @IBOutlet weak var primaryButton: UIButton!
    @IBOutlet weak var forgotButton: UIButton!
    @IBOutlet weak var googleButton: UIButton!
    @IBOutlet weak var microsoftButton: UIButton!
    @IBOutlet weak var spinner: UIActivityIndicatorView!

    override func viewDidLoad() {
        super.viewDidLoad()
        applyLocalization()
        updateConfigBanner()
    }

    private func applyLocalization() {
        titleLabel.text = L("app.name")
        subtitleLabel.text = L("auth.subtitle")
        configWarningLabel.text = L("auth.notConfigured")

        modeSegment.setTitle(L("auth.mode.signIn"), forSegmentAt: 0)
        modeSegment.setTitle(L("auth.mode.register"), forSegmentAt: 1)

        emailField.placeholder = L("auth.emailPlaceholder")
        passwordField.placeholder = L("auth.passwordPlaceholder")

        setButtonTitle(primaryButton, L("auth.mode.signIn"))
        forgotButton.setTitle(L("auth.forgotPassword"), for: .normal)
        setButtonTitle(googleButton, L("auth.googleButton"))
        setButtonTitle(microsoftButton, L("auth.microsoftButton"))
    }

    private func setButtonTitle(_ button: UIButton, _ title: String) {
        if var config = button.configuration {
            config.title = title
            button.configuration = config
        } else {
            button.setTitle(title, for: .normal)
        }
    }

    private func updateConfigBanner() {
        configWarningLabel.isHidden = AuthService.shared.isFirebaseConfigured
    }

    @IBAction func modeChanged(_ sender: UISegmentedControl) {
        let isRegister = modeSegment.selectedSegmentIndex == 1
        setButtonTitle(primaryButton, isRegister ? L("auth.mode.register") : L("auth.mode.signIn"))
        forgotButton.isHidden = isRegister
    }

    @IBAction func primaryTapped(_ sender: UIButton) {
        let email = (emailField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let password = passwordField.text ?? ""
        guard !email.isEmpty, !password.isEmpty else {
            showAlert(title: L("common.error"), message: L("auth.missingFields"))
            return
        }

        let isRegister = modeSegment.selectedSegmentIndex == 1
        runAuthTask {
            if isRegister {
                try await AuthService.shared.register(email: email, password: password)
            } else {
                try await AuthService.shared.signIn(email: email, password: password)
            }
        }
    }

    @IBAction func forgotTapped(_ sender: UIButton) {
        let email = (emailField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else {
            showAlert(title: L("common.notice"), message: L("auth.emailRequired"))
            return
        }

        setLoading(true)
        Task {
            do {
                try await AuthService.shared.sendPasswordReset(email: email)
                setLoading(false)
                showAlert(title: L("common.notice"), message: L("auth.resetSent"))
            } catch {
                setLoading(false)
                showAlert(title: L("common.error"), message: AuthService.friendlyMessage(for: error))
            }
        }
    }

    @IBAction func googleTapped(_ sender: UIButton) {
        runAuthTask {
            try await AuthService.shared.signInWithGoogle(presenting: self)
        }
    }

    @IBAction func microsoftTapped(_ sender: UIButton) {
        runAuthTask {
            try await AuthService.shared.signInWithMicrosoft()
        }
    }

    private func runAuthTask(_ operation: @escaping () async throws -> Void) {
        view.endEditing(true)
        setLoading(true)
        Task {
            do {
                try await operation()
                setLoading(false)
                SceneDelegate.setRootViewController(storyboardID: "MainTabBarController")
            } catch {
                setLoading(false)
                showAlert(title: L("common.error"), message: AuthService.friendlyMessage(for: error))
            }
        }
    }

    private func setLoading(_ loading: Bool) {
        [modeSegment, emailField, passwordField, primaryButton, forgotButton, googleButton, microsoftButton].forEach {
            $0?.isEnabled = !loading
        }
        if loading {
            spinner.startAnimating()
        } else {
            spinner.stopAnimating()
        }
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
        present(alert, animated: true)
    }
}
