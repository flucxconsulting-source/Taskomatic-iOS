//
//  TaskEditViewController.swift
//  Taskomatic-iOS
//
//  Create or edit a Taskomatic task including title, description, scheduled date,
//  daily recurrence, optional reminder, and cumulative/percentage calculation settings.
//

import UIKit

class TaskEditViewController: UIViewController {

    var existingTask: TaskItem?
    var onSaved: ((TaskItem) -> Void)?

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()

    private let titleField = UITextField()
    private let descriptionField = UITextField()
    private let datePicker = UIDatePicker()
    private let dailySwitch = UISwitch()
    private let reminderSwitch = UISwitch()
    private let modeSegment = UISegmentedControl(items: TaskCalculationMode.allCases.map { $0.localizedTitle })
    private let baseField = UITextField()
    private let unitField = UITextField()
    private let percentageField = UITextField()
    private let maxField = UITextField()
    private let previewLabel = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupNavigation()
        setupForm()
        populateExistingTask()
        updatePreview()
    }

    private func setupNavigation() {
        title = existingTask == nil ? L("form.newTitle") : L("form.editTitle")
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .cancel,
            target: self,
            action: #selector(cancelTapped)
        )
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .save,
            target: self,
            action: #selector(saveTapped)
        )
    }

    private func setupForm() {
        view.backgroundColor = .systemBackground

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .interactive
        view.addSubview(scrollView)

        stackView.axis = .vertical
        stackView.spacing = 12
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

        titleField.borderStyle = .roundedRect
        titleField.placeholder = L("form.titlePlaceholder")
        descriptionField.borderStyle = .roundedRect
        descriptionField.placeholder = L("form.descriptionPlaceholder")

        datePicker.datePickerMode = .dateAndTime
        datePicker.preferredDatePickerStyle = .compact
        datePicker.addTarget(self, action: #selector(inputsChanged), for: .valueChanged)

        modeSegment.selectedSegmentIndex = 0
        modeSegment.addTarget(self, action: #selector(inputsChanged), for: .valueChanged)

        baseField.borderStyle = .roundedRect
        baseField.keyboardType = .decimalPad
        baseField.text = "1"
        baseField.addTarget(self, action: #selector(inputsChanged), for: .editingChanged)

        unitField.borderStyle = .roundedRect
        unitField.placeholder = "€, min"
        unitField.addTarget(self, action: #selector(inputsChanged), for: .editingChanged)

        percentageField.borderStyle = .roundedRect
        percentageField.keyboardType = .decimalPad
        percentageField.text = "50"
        percentageField.addTarget(self, action: #selector(inputsChanged), for: .editingChanged)

        maxField.borderStyle = .roundedRect
        maxField.keyboardType = .decimalPad
        maxField.placeholder = "Optional"
        maxField.addTarget(self, action: #selector(inputsChanged), for: .editingChanged)

        previewLabel.font = .preferredFont(forTextStyle: .headline)
        previewLabel.textColor = .systemBlue
        previewLabel.numberOfLines = 0

        addLabeledRow(L("form.titleLabel"), control: titleField)
        addLabeledRow(L("form.descriptionLabel"), control: descriptionField)
        addSwitchRow(L("form.dateLabel"), control: datePicker)
        addSwitchRow(L("form.dailySwitch"), control: dailySwitch)
        addSwitchRow(L("form.reminderSwitch"), control: reminderSwitch)
        addLabeledRow(L("form.modeLabel"), control: modeSegment)
        addLabeledRow(L("form.baseLabel"), control: baseField)
        addLabeledRow(L("form.unitLabel"), control: unitField)
        addLabeledRow(L("form.percentageLabel"), control: percentageField)
        addLabeledRow(L("form.maxLabel"), control: maxField)
        addLabeledRow(L("form.previewLabel"), control: previewLabel)
    }

    private func addLabeledRow(_ labelText: String, control: UIView) {
        let label = UILabel()
        label.text = labelText
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        stackView.addArrangedSubview(label)
        stackView.addArrangedSubview(control)
    }

    private func addSwitchRow(_ labelText: String, control: UIView) {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        row.distribution = .equalSpacing
        let label = UILabel()
        label.text = labelText
        label.font = .preferredFont(forTextStyle: .body)
        row.addArrangedSubview(label)
        row.addArrangedSubview(control)
        stackView.addArrangedSubview(row)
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

    @objc private func inputsChanged() {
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

    @objc private func cancelTapped() {
        dismiss(animated: true)
    }

    @objc private func saveTapped() {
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

        navigationItem.rightBarButtonItem?.isEnabled = false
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
                navigationItem.rightBarButtonItem?.isEnabled = true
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
