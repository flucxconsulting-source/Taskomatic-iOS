//
//  DeviceControlsViewController.swift
//  Taskomatic-iOS
//
//  Controls the three iPhone functions:
//  1. UserNotifications permission & 2s test notification
//  2. UIKit screen brightness slider & restore
//  3. AVFoundation flashlight switch with explicit Simulator preview fallback
//  Plus Task Focus session start/end lifecycle cleanup.
//

import UIKit
import UserNotifications

class DeviceControlsViewController: UIViewController {

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()

    private let notifStatusLabel = UILabel()
    private let notifTestButton = UIButton(type: .system)

    private let brightnessLabel = UILabel()
    private let brightnessSlider = UISlider()
    private let brightnessRestoreButton = UIButton(type: .system)
    private let brightnessSimNoticeLabel = UILabel()

    private let torchCapabilityLabel = UILabel()
    private let torchSwitch = UISwitch()
    private let torchPreviewLabel = UILabel()

    private let sessionStatusLabel = UILabel()
    private let sessionStartButton = UIButton(type: .system)
    private let sessionEndButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("device.title")
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshState()
    }

    private func setupUI() {
        view.backgroundColor = .systemGroupedBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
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

            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stackView.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24)
        ])

        // 1. Notifications
        addSectionHeader(L("device.notificationsSection"))
        notifStatusLabel.numberOfLines = 0
        notifTestButton.configuration = .filled()
        notifTestButton.setTitle(L("device.testNotificationButton"), for: .normal)
        notifTestButton.addTarget(self, action: #selector(sendTestNotificationTapped), for: .touchUpInside)
        stackView.addArrangedSubview(notifStatusLabel)
        stackView.addArrangedSubview(notifTestButton)

        // 2. Brightness
        addSectionHeader(L("device.brightnessSection"))
        brightnessSlider.minimumValue = 0.05
        brightnessSlider.maximumValue = 1.0
        brightnessSlider.addTarget(self, action: #selector(brightnessChanged), for: .valueChanged)
        brightnessRestoreButton.configuration = .tinted()
        brightnessRestoreButton.setTitle(L("device.brightnessRestore"), for: .normal)
        brightnessRestoreButton.addTarget(self, action: #selector(restoreBrightnessTapped), for: .touchUpInside)
        brightnessSimNoticeLabel.text = L("device.brightnessSimNotice")
        brightnessSimNoticeLabel.font = .preferredFont(forTextStyle: .caption1)
        brightnessSimNoticeLabel.textColor = .secondaryLabel
        brightnessSimNoticeLabel.numberOfLines = 0
        brightnessSimNoticeLabel.isHidden = !DeviceService.shared.isSimulator
        stackView.addArrangedSubview(brightnessLabel)
        stackView.addArrangedSubview(brightnessSlider)
        stackView.addArrangedSubview(brightnessRestoreButton)
        stackView.addArrangedSubview(brightnessSimNoticeLabel)

        // 3. Flashlight
        addSectionHeader(L("device.torchSection"))
        torchCapabilityLabel.numberOfLines = 0
        torchCapabilityLabel.font = .preferredFont(forTextStyle: .footnote)
        torchCapabilityLabel.textColor = .secondaryLabel
        let torchRow = UIStackView()
        torchRow.axis = .horizontal
        torchRow.alignment = .center
        torchRow.distribution = .equalSpacing
        let torchTitle = UILabel()
        torchTitle.text = L("device.torchLabel")
        torchSwitch.addTarget(self, action: #selector(torchToggled), for: .valueChanged)
        torchRow.addArrangedSubview(torchTitle)
        torchRow.addArrangedSubview(torchSwitch)
        torchPreviewLabel.font = .preferredFont(forTextStyle: .caption1)
        torchPreviewLabel.textColor = .systemOrange
        torchPreviewLabel.numberOfLines = 0
        stackView.addArrangedSubview(torchCapabilityLabel)
        stackView.addArrangedSubview(torchRow)
        stackView.addArrangedSubview(torchPreviewLabel)

        // 4. Focus Session
        addSectionHeader(L("device.sessionSection"))
        sessionStatusLabel.numberOfLines = 0
        sessionStartButton.configuration = .tinted()
        sessionStartButton.setTitle(L("device.sessionStart"), for: .normal)
        sessionStartButton.addTarget(self, action: #selector(startSessionTapped), for: .touchUpInside)
        sessionEndButton.configuration = .bordered()
        sessionEndButton.setTitle(L("device.sessionEnd"), for: .normal)
        sessionEndButton.addTarget(self, action: #selector(endSessionTapped), for: .touchUpInside)
        stackView.addArrangedSubview(sessionStatusLabel)
        stackView.addArrangedSubview(sessionStartButton)
        stackView.addArrangedSubview(sessionEndButton)
    }

    private func addSectionHeader(_ text: String) {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        stackView.addArrangedSubview(label)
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

    @objc private func sendTestNotificationTapped() {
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

    @objc private func brightnessChanged() {
        DeviceService.shared.setBrightness(CGFloat(brightnessSlider.value))
        updateBrightnessUI()
    }

    @objc private func restoreBrightnessTapped() {
        _ = DeviceService.shared.restoreBrightness()
        DeviceService.shared.captureOriginalBrightnessIfNeeded()
        updateBrightnessUI()
    }

    @objc private func torchToggled() {
        let result = DeviceService.shared.setTorch(on: torchSwitch.isOn)
        torchSwitch.isOn = result.isOn
        torchPreviewLabel.text = result.statusMessage
        torchPreviewLabel.isHidden = !result.isSimulatedPreview
    }

    @objc private func startSessionTapped() {
        DeviceService.shared.startFocusSession()
        updateSessionUI()
    }

    @objc private func endSessionTapped() {
        DeviceService.shared.endFocusSessionAndRestore()
        refreshState()
    }

    private func showAlert(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
        present(alert, animated: true)
    }
}
