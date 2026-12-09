//
//  LoginViewController.swift
//  Taskomatic-iOS
//
//  Handles Email/Password Sign In & Registration, Password Reset,
//  Google Sign-In, and Microsoft OAuth via FirebaseAuth.
//

import UIKit

class LoginViewController: UIViewController {

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()

    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let configWarningLabel = UILabel()
    private let modeSegment = UISegmentedControl(items: [L("auth.mode.signIn"), L("auth.mode.register")])
    private let emailField = UITextField()
    private let passwordField = UITextField()
    private let primaryButton = UIButton(type: .system)
    private let forgotButton = UIButton(type: .system)
    private let googleButton = UIButton(type: .system)
    private let microsoftButton = UIButton(type: .system)
    private let spinner = UIActivityIndicatorView(style: .medium)

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        updateConfigBanner()
    }

    private func setupUI() {
        view.backgroundColor = .systemBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .interactive
        view.addSubview(scrollView)

        stackView.axis = .vertical
        stackView.spacing = 14
        stackView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stackView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 28),
            stackView.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 24),
            stackView.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -24),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24)
        ])

        titleLabel.text = L("app.name")
        titleLabel.font = .preferredFont(forTextStyle: .largeTitle)
        titleLabel.textAlignment = .center

        subtitleLabel.text = L("auth.subtitle")
        subtitleLabel.font = .preferredFont(forTextStyle: .subheadline)
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0

        configWarningLabel.text = L("auth.notConfigured")
        configWarningLabel.font = .preferredFont(forTextStyle: .footnote)
        configWarningLabel.textColor = .systemOrange
        configWarningLabel.numberOfLines = 0
        configWarningLabel.textAlignment = .center

        modeSegment.selectedSegmentIndex = 0
        modeSegment.addTarget(self, action: #selector(modeChanged), for: .valueChanged)

        configureTextField(emailField, placeholder: L("auth.emailPlaceholder"), isSecure: false)
        emailField.keyboardType = .emailAddress
        emailField.autocapitalizationType = .none
        emailField.autocorrectionType = .no
        emailField.textContentType = .emailAddress

        configureTextField(passwordField, placeholder: L("auth.passwordPlaceholder"), isSecure: true)
        passwordField.textContentType = .password

        var primaryConfig = UIButton.Configuration.filled()
        primaryConfig.title = L("auth.mode.signIn")
        primaryConfig.cornerStyle = .medium
        primaryConfig.buttonSize = .large
        primaryButton.configuration = primaryConfig
        primaryButton.addTarget(self, action: #selector(primaryTapped), for: .touchUpInside)

        forgotButton.setTitle(L("auth.forgotPassword"), for: .normal)
        forgotButton.addTarget(self, action: #selector(forgotTapped), for: .touchUpInside)

        var googleConfig = UIButton.Configuration.tinted()
        googleConfig.title = L("auth.googleButton")
        googleConfig.image = UIImage(systemName: "g.circle.fill")
        googleConfig.imagePadding = 8
        googleConfig.cornerStyle = .medium
        googleConfig.buttonSize = .large
        googleButton.configuration = googleConfig
        googleButton.addTarget(self, action: #selector(googleTapped), for: .touchUpInside)

        var msConfig = UIButton.Configuration.tinted()
        msConfig.title = L("auth.microsoftButton")
        msConfig.image = UIImage(systemName: "square.grid.2x2.fill")
        msConfig.imagePadding = 8
        msConfig.cornerStyle = .medium
        msConfig.buttonSize = .large
        microsoftButton.configuration = msConfig
        microsoftButton.addTarget(self, action: #selector(microsoftTapped), for: .touchUpInside)

        spinner.hidesWhenStopped = true

        [titleLabel, subtitleLabel, configWarningLabel, modeSegment, emailField,
         passwordField, primaryButton, forgotButton, googleButton, microsoftButton, spinner].forEach {
            stackView.addArrangedSubview($0)
        }
    }

    private func configureTextField(_ field: UITextField, placeholder: String, isSecure: Bool) {
        field.placeholder = placeholder
        field.borderStyle = .roundedRect
        field.isSecureTextEntry = isSecure
        field.heightAnchor.constraint(equalToConstant: 44).isActive = true
    }

    private func updateConfigBanner() {
        configWarningLabel.isHidden = AuthService.shared.isFirebaseConfigured
    }

    @objc private func modeChanged() {
        let isRegister = modeSegment.selectedSegmentIndex == 1
        var config = primaryButton.configuration
        config?.title = isRegister ? L("auth.mode.register") : L("auth.mode.signIn")
        primaryButton.configuration = config
        forgotButton.isHidden = isRegister
    }

    @objc private func primaryTapped() {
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

    @objc private func forgotTapped() {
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

    @objc private func googleTapped() {
        runAuthTask {
            try await AuthService.shared.signInWithGoogle(presenting: self)
        }
    }

    @objc private func microsoftTapped() {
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
            $0.isEnabled = !loading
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
