//
//  SettingsViewController.swift
//  Taskomatic-iOS
//
//  Displays current Firebase user account info, localization note, and Sign Out.
//  UI layout and controls are defined visually in Main.storyboard.
//

import FirebaseAuth
import UIKit

class SettingsViewController: UIViewController {

    @IBOutlet weak var stackView: UIStackView!
    @IBOutlet weak var accountTitleLabel: UILabel!
    @IBOutlet weak var emailLabel: UILabel!
    @IBOutlet weak var providerLabel: UILabel!
    @IBOutlet weak var uidLabel: UILabel!
    @IBOutlet weak var languageLabel: UILabel!
    @IBOutlet weak var signOutButton: UIButton!

    override func viewDidLoad() {
        super.viewDidLoad()
        applyLocalization()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshAccountInfo()
    }

    private func applyLocalization() {
        title = L("settings.title")
        accountTitleLabel.text = L("settings.accountLabel")
        languageLabel.text = L("settings.languageLabel")
        if var config = signOutButton.configuration {
            config.title = L("settings.signOutButton")
            signOutButton.configuration = config
        } else {
            signOutButton.setTitle(L("settings.signOutButton"), for: .normal)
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

    @IBAction func signOutTapped(_ sender: UIButton) {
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
