//
//  DeviceControlsViewController.swift
//  Taskomatic-iOS
//
//  Controls the three iPhone functions:
//  1. UserNotifications permission & 2s test notification
//  2. UIKit screen brightness slider & restore
//  3. AVFoundation flashlight switch with explicit Simulator preview fallback
//  Plus Task Focus session start/end lifecycle cleanup.
//  UI layout and controls are defined visually in Main.storyboard.
//

import UIKit
import UserNotifications

class DeviceControlsViewController: UIViewController {

    @IBOutlet weak var scrollView: UIScrollView!
    @IBOutlet weak var stackView: UIStackView!

    @IBOutlet weak var notificationsHeaderLabel: UILabel!
    @IBOutlet weak var notifStatusLabel: UILabel!
    @IBOutlet weak var notifTestButton: UIButton!

    @IBOutlet weak var brightnessHeaderLabel: UILabel!
    @IBOutlet weak var brightnessLabel: UILabel!
    @IBOutlet weak var brightnessSlider: UISlider!
    @IBOutlet weak var brightnessRestoreButton: UIButton!
    @IBOutlet weak var brightnessSimNoticeLabel: UILabel!

    @IBOutlet weak var torchHeaderLabel: UILabel!
    @IBOutlet weak var torchCapabilityLabel: UILabel!
    @IBOutlet weak var torchTitleLabel: UILabel!
    @IBOutlet weak var torchSwitch: UISwitch!
    @IBOutlet weak var torchPreviewLabel: UILabel!

    @IBOutlet weak var sessionHeaderLabel: UILabel!
    @IBOutlet weak var sessionStatusLabel: UILabel!
    @IBOutlet weak var sessionStartButton: UIButton!
    @IBOutlet weak var sessionEndButton: UIButton!

    override func viewDidLoad() {
        super.viewDidLoad()
        applyLocalization()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshState()
    }

    private func applyLocalization() {
        title = L("device.title")

        notificationsHeaderLabel.text = L("device.notificationsSection")
        setButtonTitle(notifTestButton, L("device.testNotificationButton"))

        brightnessHeaderLabel.text = L("device.brightnessSection")
        setButtonTitle(brightnessRestoreButton, L("device.brightnessRestore"))
        brightnessSimNoticeLabel.text = L("device.brightnessSimNotice")
        brightnessSimNoticeLabel.isHidden = !DeviceService.shared.isSimulator

        torchHeaderLabel.text = L("device.torchSection")
        torchTitleLabel.text = L("device.torchLabel")

        sessionHeaderLabel.text = L("device.sessionSection")
        setButtonTitle(sessionStartButton, L("device.sessionStart"))
        setButtonTitle(sessionEndButton, L("device.sessionEnd"))
    }

    private func setButtonTitle(_ button: UIButton, _ title: String) {
        if var config = button.configuration {
            config.title = title
            button.configuration = config
        } else {
            button.setTitle(title, for: .normal)
        }
    }

    private func refreshState() {
        DeviceService.shared.captureOriginalBrightnessIfNeeded()
        updateBrightnessUI()
        updateTorchUI()
        updateSessionUI()
        Task {
            let status = await DeviceService.shared.notificationAuthorizationStatus()
            switch status {
            case .authorized, .provisional, .ephemeral:
                notifStatusLabel.text = L("device.notifStatusGranted")
            case .denied:
                notifStatusLabel.text = L("device.notifStatusDenied")
            case .notDetermined:
                notifStatusLabel.text = L("device.notifStatusUnknown")
            @unknown default:
                notifStatusLabel.text = L("device.notifStatusUnknown")
            }
        }
    }

    private func updateBrightnessUI() {
        let current = DeviceService.shared.currentBrightness
        let original = DeviceService.shared.originalBrightness ?? current
        brightnessSlider.value = Float(current)
        brightnessLabel.text = LF("device.brightnessFormat", Int((current * 100).rounded()), Int((original * 100).rounded()))
    }

    private func updateTorchUI() {
        let available = DeviceService.shared.hasHardwareTorch
        torchCapabilityLabel.text = available ? L("device.torchAvailable") : L("device.torchUnavailable")
        torchSwitch.isOn = DeviceService.shared.isTorchOn
        if available {
            torchPreviewLabel.isHidden = true
        } else {
            torchPreviewLabel.isHidden = false
            torchPreviewLabel.text = DeviceService.shared.isTorchOn ? L("device.torchPreviewOn") : L("device.torchPreviewOff")
        }
    }

    private func updateSessionUI() {
        let active = DeviceService.shared.isFocusSessionActive
        sessionStatusLabel.text = active ? L("device.sessionActive") : L("device.sessionIdle")
        sessionStartButton.isEnabled = !active
        sessionEndButton.isEnabled = active
    }

    @IBAction func sendTestNotificationTapped(_ sender: UIButton) {
        Task {
            do {
                try await DeviceService.shared.scheduleTestNotification()
                refreshState()
                showAlert(title: L("common.notice"), message: L("device.testNotifScheduled"))
            } catch {
                refreshState()
                showAlert(title: L("common.error"), message: error.localizedDescription)
            }
        }
    }

    @IBAction func brightnessChanged(_ sender: UISlider) {
        DeviceService.shared.setBrightness(CGFloat(brightnessSlider.value))
        updateBrightnessUI()
    }

    @IBAction func restoreBrightnessTapped(_ sender: UIButton) {
        _ = DeviceService.shared.restoreBrightness()
        DeviceService.shared.captureOriginalBrightnessIfNeeded()
        updateBrightnessUI()
    }

    @IBAction func torchToggled(_ sender: UISwitch) {
        let result = DeviceService.shared.setTorch(on: torchSwitch.isOn)
        torchSwitch.isOn = result.isOn
        torchPreviewLabel.text = result.statusMessage
        torchPreviewLabel.isHidden = !result.isSimulatedPreview
    }

    @IBAction func startSessionTapped(_ sender: UIButton) {
        DeviceService.shared.startFocusSession()
        updateSessionUI()
    }

    @IBAction func endSessionTapped(_ sender: UIButton) {
        DeviceService.shared.endFocusSessionAndRestore()
        refreshState()
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
        present(alert, animated: true)
    }
}
