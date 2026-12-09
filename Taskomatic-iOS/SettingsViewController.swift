//
//  SettingsViewController.swift
//  Taskomatic-iOS
//
//  Displays current Firebase user account info, localization note,
//  access to the isolated Missed-Day Simulator Demo, and Sign Out.
//

import FirebaseAuth
import UIKit

class SettingsViewController: UIViewController {

    private let stackView = UIStackView()
    private let accountTitleLabel = UILabel()
    private let emailLabel = UILabel()
    private let providerLabel = UILabel()
    private let uidLabel = UILabel()
    private let languageLabel = UILabel()
    private let demoButton = UIButton(type: .system)
    private let signOutButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("settings.title")
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAccountInfo()
    }

    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground

        stackView.axis = .vertical
        stackView.spacing = 12
        stackView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            stackView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])

        accountTitleLabel.text = L("settings.accountLabel")
        accountTitleLabel.font = .preferredFont(forTextStyle: .headline)

        emailLabel.font = .preferredFont(forTextStyle: .body)
        emailLabel.numberOfLines = 0

        providerLabel.font = .preferredFont(forTextStyle: .subheadline)
        providerLabel.textColor = .secondaryLabel

        uidLabel.font = .preferredFont(forTextStyle: .caption1)
        uidLabel.textColor = .secondaryLabel
        uidLabel.numberOfLines = 0

        languageLabel.text = L("settings.languageLabel")
        languageLabel.font = .preferredFont(forTextStyle: .footnote)
        languageLabel.textColor = .secondaryLabel
        languageLabel.numberOfLines = 0

        demoButton.configuration = .tinted()
        demoButton.setTitle(L("settings.demoButton"), for: .normal)
        demoButton.addTarget(self, action: #selector(openDemoTapped), for: .touchUpInside)

        var signOutConfig = UIButton.Configuration.filled()
        signOutConfig.title = L("settings.signOutButton")
        signOutConfig.baseBackgroundColor = .systemRed
        signOutButton.configuration = signOutConfig
        signOutButton.addTarget(self, action: #selector(signOutTapped), for: .touchUpInside)

        [accountTitleLabel, emailLabel, providerLabel, uidLabel, languageLabel, demoButton, signOutButton].forEach {
            stackView.addArrangedSubview($0)
        }
    }

    private func refreshAccountInfo() {
        if let user = AuthService.shared.currentUser {
            emailLabel.text = user.email ?? user.uid
            providerLabel.text = LF("settings.providerLabel", AuthService.shared.currentProviderName)
            uidLabel.text = LF("settings.uidLabel", user.uid)
        } else {
            emailLabel.text = L("settings.notSignedIn")
            providerLabel.text = ""
            uidLabel.text = ""
        }
    }

    @objc private func openDemoTapped() {
        let storyboard = UIStoryboard(name: "Main", bundle: nil)
        let demoVC = storyboard.instantiateViewController(withIdentifier: "CalculatorDemoViewController")
        let nav = UINavigationController(rootViewController: demoVC)
        present(nav, animated: true)
    }

    @objc private func signOutTapped() {
        let alert = UIAlertController(title: L("settings.signOutButton"), message: L("settings.signOutConfirm"), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("common.cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: L("settings.signOutButton"), style: .destructive) { [weak self] _ in
            DeviceService.shared.endFocusSessionAndRestore()
            do {
                try AuthService.shared.signOut()
                SceneDelegate.setRootViewController(storyboardID: "LoginViewController")
            } catch {
                let errAlert = UIAlertController(title: L("common.error"), message: error.localizedDescription, preferredStyle: .alert)
                errAlert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
                self?.present(errAlert, animated: true)
            }
        })
        present(alert, animated: true)
    }
}
