//
//  TaskEditViewController.swift
//  Taskomatic-iOS
//
//  Create or edit a Taskomatic task including title, description, scheduled date,
//  daily recurrence, optional reminder, and cumulative/percentage calculation settings.
//  UI layout and controls are defined visually in Main.storyboard.
//

import UIKit

class TaskEditViewController: UIViewController {

    var existingTask: TaskItem?
    var onSaved: ((TaskItem) -> Void)?

    @IBOutlet weak var scrollView: UIScrollView!
    @IBOutlet weak var stackView: UIStackView!

    @IBOutlet weak var titleHeaderLabel: UILabel!
    @IBOutlet weak var titleField: UITextField!
    @IBOutlet weak var descriptionHeaderLabel: UILabel!
    @IBOutlet weak var descriptionField: UITextField!
    @IBOutlet weak var dateLabel: UILabel!
    @IBOutlet weak var datePicker: UIDatePicker!
    @IBOutlet weak var dailyLabel: UILabel!
    @IBOutlet weak var dailySwitch: UISwitch!
    @IBOutlet weak var reminderLabel: UILabel!
    @IBOutlet weak var reminderSwitch: UISwitch!
    @IBOutlet weak var modeHeaderLabel: UILabel!
    @IBOutlet weak var modeSegment: UISegmentedControl!
    @IBOutlet weak var baseHeaderLabel: UILabel!
    @IBOutlet weak var baseField: UITextField!
    @IBOutlet weak var unitHeaderLabel: UILabel!
    @IBOutlet weak var unitField: UITextField!
    @IBOutlet weak var percentageHeaderLabel: UILabel!
    @IBOutlet weak var percentageField: UITextField!
    @IBOutlet weak var maxHeaderLabel: UILabel!
    @IBOutlet weak var maxField: UITextField!
    @IBOutlet weak var previewHeaderLabel: UILabel!
    @IBOutlet weak var previewLabel: UILabel!

    @IBOutlet weak var cancelBarButton: UIBarButtonItem!
    @IBOutlet weak var saveBarButton: UIBarButtonItem!

    override func viewDidLoad() {
        super.viewDidLoad()
        applyLocalization()
        populateExistingTask()
        updatePreview()
    }

    private func applyLocalization() {
        title = existingTask == nil ? L("form.newTitle") : L("form.editTitle")

        titleHeaderLabel.text = L("form.titleLabel")
        titleField.placeholder = L("form.titlePlaceholder")
        descriptionHeaderLabel.text = L("form.descriptionLabel")
        descriptionField.placeholder = L("form.descriptionPlaceholder")
        dateLabel.text = L("form.dateLabel")
        dailyLabel.text = L("form.dailySwitch")
        reminderLabel.text = L("form.reminderSwitch")
        modeHeaderLabel.text = L("form.modeLabel")

        for (index, mode) in TaskCalculationMode.allCases.enumerated() where index < modeSegment.numberOfSegments {
            modeSegment.setTitle(mode.localizedTitle, forSegmentAt: index)
        }

        baseHeaderLabel.text = L("form.baseLabel")
        unitHeaderLabel.text = L("form.unitLabel")
        percentageHeaderLabel.text = L("form.percentageLabel")
        maxHeaderLabel.text = L("form.maxLabel")
        previewHeaderLabel.text = L("form.previewLabel")
    }

    private func populateExistingTask() {
        guard let task = existingTask else { return }
        titleField.text = task.title
        descriptionField.text = task.details
        datePicker.date = task.scheduledDate
        dailySwitch.isOn = task.isDailyRecurring
        reminderSwitch.isOn = task.reminderEnabled
        modeSegment.selectedSegmentIndex = TaskCalculationMode.allCases.firstIndex(of: task.calculationMode) ?? 0
        baseField.text = String(task.baseQuantity)
        unitField.text = task.unitLabel
        percentageField.text = String(Int((task.percentageRate * 100.0).rounded()))
        if let maxQuantity = task.maxQuantity {
            maxField.text = String(maxQuantity)
        }
    }

    @IBAction func inputsChanged(_ sender: Any) {
        updatePreview()
    }

    private func selectedMode() -> TaskCalculationMode {
        TaskCalculationMode.allCases[safe: modeSegment.selectedSegmentIndex] ?? .normal
    }

    private func updatePreview() {
        let mode = selectedMode()
        percentageField.isEnabled = (mode == .percentage)

        guard let base = parseDouble(baseField.text),
              let ratePercent = parseDouble(percentageField.text ?? "0") else {
            previewLabel.text = "-"
            return
        }

        let maxCap = maxField.text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true
            ? nil
            : parseDouble(maxField.text)

        let misses = CumulativeTaskCalculator.consecutiveMissedDays(
            scheduledDate: datePicker.date,
            isCompleted: existingTask?.isCompleted ?? false
        )

        do {
            let value = try CumulativeTaskCalculator.calculate(
                mode: mode,
                base: base,
                missedDays: misses,
                percentageRate: ratePercent / 100.0,
                maxQuantity: maxCap
            )
            let formatted = CumulativeTaskCalculator.format(amount: value, unit: unitField.text ?? "")
            previewLabel.text = "\(formatted) (n = \(misses))"
        } catch {
            previewLabel.text = error.localizedDescription
        }
    }

    @IBAction func cancelTapped(_ sender: Any) {
        dismiss(animated: true)
    }

    @IBAction func saveTapped(_ sender: Any) {
        let titleText = (titleField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !titleText.isEmpty else {
            showError(L("form.validation.titleRequired"))
            return
        }

        let mode = selectedMode()
        guard let base = parseDouble(baseField.text), base > 0 else {
            showError(L("form.validation.invalidNumber"))
            return
        }

        let percentInput = (percentageField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let ratePercent = percentInput.isEmpty ? 0.0 : (parseDouble(percentInput) ?? -1.0)
        guard ratePercent >= 0 else {
            showError(L("form.validation.invalidNumber"))
            return
        }

        let maxInput = (maxField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var maxCap: Double?
        if !maxInput.isEmpty {
            guard let parsedMax = parseDouble(maxInput), parsedMax >= base else {
                showError(L("form.validation.invalidNumber"))
                return
            }
            maxCap = parsedMax
        }

        let now = Date()
        var task = existingTask ?? TaskItem(title: titleText)
        task.title = titleText
        task.details = (descriptionField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        task.scheduledDate = datePicker.date
        task.isDailyRecurring = dailySwitch.isOn
        task.reminderEnabled = reminderSwitch.isOn
        task.calculationMode = mode
        task.baseQuantity = base
        task.unitLabel = (unitField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        task.percentageRate = ratePercent / 100.0
        task.maxQuantity = maxCap
        task.updatedAt = now

        saveBarButton.isEnabled = false
        Task {
            do {
                let saved: TaskItem
                if existingTask == nil {
                    saved = try await APIService.shared.createTask(task)
                } else {
                    saved = try await APIService.shared.updateTask(task)
                }
                await DeviceService.shared.syncReminder(for: saved)
                onSaved?(saved)
                dismiss(animated: true)
            } catch {
                saveBarButton.isEnabled = true
                showError(error.localizedDescription)
            }
        }
    }

    private func parseDouble(_ text: String?) -> Double? {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "."),
              !raw.isEmpty else {
            return nil
        }
        return Double(raw)
    }

    private func showError(_ message: String) {
        let alert = UIAlertController(title: L("common.error"), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: L("common.ok"), style: .default))
        present(alert, animated: true)
    }
}

private extension Collection {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
