//
//  CalculatorDemoViewController.swift
//  Taskomatic-iOS
//
//  Isolated demonstration screen to simulate consecutive missed days `n`
//  across Normal, Cumulative (€1), and Percentage (30 min @ 50%, cap 60)
//  without mutating the device clock or any real Firestore task data.
//

import UIKit

class CalculatorDemoViewController: UIViewController {

    private let stackView = UIStackView()
    private let bannerLabel = UILabel()
    private let missedLabel = UILabel()
    private let stepper = UIStepper()
    private let normalResultLabel = UILabel()
    private let cumulativeResultLabel = UILabel()
    private let percentageUncappedLabel = UILabel()
    private let percentageCappedLabel = UILabel()
    private let completeButton = UIButton(type: .system)
    private let resetButton = UIButton(type: .system)

    private var simulatedMissedDays = 3

    override func viewDidLoad() {
        super.viewDidLoad()
        title = L("demo.title")
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .done,
            target: self,
            action: #selector(doneTapped)
        )
        setupUI()
        updateCalculations()
    }

    private func setupUI() {
        view.backgroundColor = .systemBackground

        stackView.axis = .vertical
        stackView.spacing = 14
        stackView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            stackView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stackView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20)
        ])

        bannerLabel.text = L("demo.banner")
        bannerLabel.font = .preferredFont(forTextStyle: .footnote)
        bannerLabel.textColor = .systemOrange
        bannerLabel.numberOfLines = 0

        let stepperRow = UIStackView()
        stepperRow.axis = .horizontal
        stepperRow.alignment = .center
        stepperRow.distribution = .equalSpacing
        missedLabel.font = .preferredFont(forTextStyle: .headline)
        stepper.minimumValue = 0
        stepper.maximumValue = 30
        stepper.value = Double(simulatedMissedDays)
        stepper.addTarget(self, action: #selector(stepperChanged), for: .valueChanged)
        stepperRow.addArrangedSubview(missedLabel)
        stepperRow.addArrangedSubview(stepper)

        [normalResultLabel, cumulativeResultLabel, percentageUncappedLabel, percentageCappedLabel].forEach {
            $0.font = .preferredFont(forTextStyle: .body)
            $0.numberOfLines = 0
        }

        completeButton.configuration = .filled()
        completeButton.setTitle(L("demo.simulateComplete"), for: .normal)
        completeButton.addTarget(self, action: #selector(simulateCompleteTapped), for: .touchUpInside)

        resetButton.configuration = .tinted()
        resetButton.setTitle(L("demo.reset"), for: .normal)
        resetButton.addTarget(self, action: #selector(resetTapped), for: .touchUpInside)

        [bannerLabel, stepperRow, normalResultLabel, cumulativeResultLabel,
         percentageUncappedLabel, percentageCappedLabel, completeButton, resetButton].forEach {
            stackView.addArrangedSubview($0)
        }
    }

    private func updateCalculations() {
        let n = simulatedMissedDays
        missedLabel.text = LF("demo.missedDays", n)

        let normalVal = (try? CumulativeTaskCalculator.calculate(mode: .normal, base: 1, missedDays: n)) ?? 1
        let cumulativeVal = (try? CumulativeTaskCalculator.calculate(mode: .cumulative, base: 1, missedDays: n)) ?? 1
        let percentUncapped = (try? CumulativeTaskCalculator.calculate(mode: .percentage, base: 30, missedDays: n, percentageRate: 0.5)) ?? 30
        let percentCapped = (try? CumulativeTaskCalculator.calculate(mode: .percentage, base: 30, missedDays: n, percentageRate: 0.5, maxQuantity: 60)) ?? 30

        normalResultLabel.text = "\(L("form.mode.normal")): " + LF(
            "demo.resultFormat",
            CumulativeTaskCalculator.format(amount: normalVal, unit: "€"),
            "€1",
            n
        )
        cumulativeResultLabel.text = "\(L("form.mode.cumulative")): " + LF(
            "demo.resultFormat",
            CumulativeTaskCalculator.format(amount: cumulativeVal, unit: "€"),
            "€1",
            n
        )
        percentageUncappedLabel.text = "\(L("form.mode.percentage")) (50%): " + LF(
            "demo.resultFormat",
            CumulativeTaskCalculator.format(amount: percentUncapped, unit: "min"),
            "30 min",
            n
        )
        percentageCappedLabel.text = "\(L("form.mode.percentage")) (50%, max 60): " + LF(
            "demo.resultFormat",
            CumulativeTaskCalculator.format(amount: percentCapped, unit: "min"),
            "30 min",
            n
        )
    }

    @objc private func stepperChanged() {
        simulatedMissedDays = Int(stepper.value)
        updateCalculations()
    }

    @objc private func simulateCompleteTapped() {
        simulatedMissedDays = 0
        stepper.value = 0
        updateCalculations()
    }

    @objc private func resetTapped() {
        simulatedMissedDays = 3
        stepper.value = 3
        updateCalculations()
    }

    @objc private func doneTapped() {
        dismiss(animated: true)
    }
}
