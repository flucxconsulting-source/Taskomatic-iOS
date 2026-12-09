//
//  DeviceService.swift
//  Taskomatic-iOS
//
//  Encapsulates the three iPhone hardware/system functions:
//  1. UserNotifications (task reminders + test notification)
//  2. UIKit Screen Brightness (slider + original brightness restore)
//  3. AVFoundation Flashlight / Torch (safe capability check + Simulator preview)
//

import AVFoundation
import Foundation
import UIKit
import UserNotifications

/// Result returned when toggling flashlight so UI never misrepresents Simulator state as hardware.
struct TorchToggleResult: Equatable {
    let isOn: Bool
    let isSimulatedPreview: Bool
    let statusMessage: String
}

final class DeviceService {
    static let shared = DeviceService()

    private(set) var originalBrightness: CGFloat?
    private(set) var isFocusSessionActive = false
    private(set) var simulatedTorchOn = false

    private init() {}

    /// True when compiled for iOS Simulator.
    var isSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    // MARK: - 1. UserNotifications

    func notificationAuthorizationStatus() async -> UNAuthorizationStatus {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return settings.authorizationStatus
    }

    func requestNotificationPermission() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Schedules a 2-second test notification for verification in Device Controls.
    func scheduleTestNotification() async throws {
        let granted = try await requestNotificationPermission()
        guard granted else {
            throw NSError(
                domain: "Taskomatic.Device",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: L("device.notifStatusDenied")]
            )
        }

        let content = UNMutableNotificationContent()
        content.title = L("device.testNotifTitle")
        content.body = L("device.testNotifBody")
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let request = UNNotificationRequest(
            identifier: "taskomatic.test.notification",
            content: content,
            trigger: trigger
        )
        try await UNUserNotificationCenter.current().add(request)
    }

    /// Schedules or cancels a local reminder for a TaskItem.
    func syncReminder(for task: TaskItem) async {
        let center = UNUserNotificationCenter.current()
        let identifier = reminderIdentifier(for: task.id)
        center.removePendingNotificationRequests(withIdentifiers: [identifier])

        guard task.reminderEnabled, !task.isCompleted else { return }

        let status = await notificationAuthorizationStatus()
        if status == .notDetermined {
            _ = try? await requestNotificationPermission()
        }

        let updatedStatus = await notificationAuthorizationStatus()
        guard updatedStatus == .authorized || updatedStatus == .provisional else { return }

        let content = UNMutableNotificationContent()
        content.title = task.title
        content.body = task.details.isEmpty ? task.formattedQuantity() : task.details
        content.sound = .default

        let trigger: UNNotificationTrigger
        if task.isDailyRecurring {
            let comps = Calendar.current.dateComponents([.hour, .minute], from: task.scheduledDate)
            trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        } else {
            guard task.scheduledDate > Date() else { return }
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: task.scheduledDate)
            trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        }

        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await center.add(request)
    }

    func cancelReminder(for taskID: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [reminderIdentifier(for: taskID)]
        )
    }

    private func reminderIdentifier(for taskID: String) -> String {
        "taskomatic.task.\(taskID)"
    }

    // MARK: - 2. Screen Brightness (UIKit)

    private var activeScreen: UIScreen? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen
    }

    var currentBrightness: CGFloat {
        activeScreen?.brightness ?? 0.5
    }

    func captureOriginalBrightnessIfNeeded() {
        if originalBrightness == nil {
            originalBrightness = currentBrightness
        }
    }

    func setBrightness(_ value: CGFloat) {
        captureOriginalBrightnessIfNeeded()
        let clamped = min(max(value, 0.0), 1.0)
        activeScreen?.brightness = clamped
    }

    @discardableResult
    func restoreBrightness() -> CGFloat {
        let target = originalBrightness ?? currentBrightness
        activeScreen?.brightness = target
        originalBrightness = nil
        return target
    }

    // MARK: - 3. Flashlight / Torch (AVFoundation)

    var hasHardwareTorch: Bool {
        guard !isSimulator,
              let device = AVCaptureDevice.default(for: .video) else {
            return false
        }
        return device.hasTorch && device.isTorchAvailable && device.isTorchModeSupported(.on)
    }

    var isTorchOn: Bool {
        if hasHardwareTorch, let device = AVCaptureDevice.default(for: .video) {
            return device.isTorchActive || device.torchMode == .on
        }
        return simulatedTorchOn
    }

    @discardableResult
    func setTorch(on: Bool) -> TorchToggleResult {
        guard hasHardwareTorch, let device = AVCaptureDevice.default(for: .video) else {
            simulatedTorchOn = on
            let message = on ? L("device.torchPreviewOn") : L("device.torchPreviewOff")
            return TorchToggleResult(isOn: on, isSimulatedPreview: true, statusMessage: message)
        }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            if on {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else {
                device.torchMode = .off
            }
            simulatedTorchOn = false
            return TorchToggleResult(
                isOn: on,
                isSimulatedPreview: false,
                statusMessage: L("device.torchAvailable")
            )
        } catch {
            simulatedTorchOn = false
            return TorchToggleResult(
                isOn: false,
                isSimulatedPreview: true,
                statusMessage: error.localizedDescription
            )
        }
    }

    // MARK: - Focus Session Lifecycle

    func startFocusSession() {
        captureOriginalBrightnessIfNeeded()
        isFocusSessionActive = true
    }

    /// Restores screen brightness and turns torch off cleanly at session end or app exit.
    func endFocusSessionAndRestore() {
        _ = restoreBrightness()
        _ = setTorch(on: false)
        isFocusSessionActive = false
    }
}
