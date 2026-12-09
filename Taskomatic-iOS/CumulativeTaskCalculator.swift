//
//  CumulativeTaskCalculator.swift
//  Taskomatic-iOS
//
//  Pure Swift calculation engine for normal, cumulative, and percentage tasks.
//  Uses calendar-day arithmetic with an explicit TimeZone to derive consecutive
//  missed days from stored dates without double-counting across relaunches/devices.
//

import Foundation

/// Calculation modes supported by Taskomatic tasks.
nonisolated enum TaskCalculationMode: String, Codable, CaseIterable, Sendable {
    case normal
    case cumulative
    case percentage

    var localizedTitle: String {
        switch self {
        case .normal: return L("form.mode.normal")
        case .cumulative: return L("form.mode.cumulative")
        case .percentage: return L("form.mode.percentage")
        }
    }
}

/// Validation errors thrown when inputs violate calculator invariants.
nonisolated enum CumulativeCalculationError: LocalizedError, Equatable, Sendable {
    case invalidBaseQuantity
    case negativeMissedDays
    case invalidPercentageRate
    case maxLessThanBase

    var errorDescription: String? {
        switch self {
        case .invalidBaseQuantity: return L("calc.error.invalidBase")
        case .negativeMissedDays: return L("calc.error.negativeMisses")
        case .invalidPercentageRate: return L("calc.error.invalidPercentage")
        case .maxLessThanBase: return L("calc.error.invalidMax")
        }
    }
}

/// Pure Swift, deterministic calculator for missed-day task quantities.
nonisolated struct CumulativeTaskCalculator: Sendable {

    /// Calculates the target quantity for a task given mode, base `B`, consecutive
    /// missed days `n`, decimal percentage `p` (e.g. 0.5 for 50%), and optional `maxQuantity >= B`.
    static func calculate(
        mode: TaskCalculationMode,
        base: Double,
        missedDays: Int,
        percentageRate: Double = 0.0,
        maxQuantity: Double? = nil
    ) throws -> Double {
        guard base.isFinite, base > 0 else {
            throw CumulativeCalculationError.invalidBaseQuantity
        }
        guard missedDays >= 0 else {
            throw CumulativeCalculationError.negativeMissedDays
        }
        guard percentageRate.isFinite, percentageRate >= 0 else {
            throw CumulativeCalculationError.invalidPercentageRate
        }
        if let maxQuantity {
            guard maxQuantity.isFinite, maxQuantity >= base else {
                throw CumulativeCalculationError.maxLessThanBase
            }
        }

        let rawAmount: Double
        switch mode {
        case .normal:
            // Normal tasks always require the base quantity B.
            rawAmount = base
        case .cumulative:
            // Cumulative: B * (1 + n)
            rawAmount = base * Double(1 + missedDays)
        case .percentage:
            // Percentage: B * (1 + p * n)
            rawAmount = base * (1.0 + percentageRate * Double(missedDays))
        }

        if let maxQuantity {
            return min(rawAmount, maxQuantity)
        }
        return rawAmount
    }

    /// Derives consecutive missed days `n` from stored dates using calendar-day arithmetic
    /// and a consistent time zone. Because `n` is derived purely from `(scheduledDate, referenceDate)`,
    /// repeated evaluations across app relaunches or multiple devices never duplicate counts.
    static func consecutiveMissedDays(
        scheduledDate: Date,
        isCompleted: Bool,
        referenceDate: Date = Date(),
        timeZone: TimeZone = .current
    ) -> Int {
        // Completion resets misses and forgives any excess.
        guard !isCompleted else { return 0 }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let scheduledStart = calendar.startOfDay(for: scheduledDate)
        let referenceStart = calendar.startOfDay(for: referenceDate)

        let diff = calendar.dateComponents([.day], from: scheduledStart, to: referenceStart).day ?? 0
        return max(0, diff)
    }

    /// Formats a calculated quantity cleanly with its unit (e.g. "€4" or "45 min").
    static func format(amount: Double, unit: String) -> String {
        let numberText: String
        if abs(amount.rounded() - amount) < 0.0001 {
            numberText = String(Int(amount.rounded()))
        } else {
            numberText = String(format: "%.2f", amount)
        }

        let trimmedUnit = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedUnit.isEmpty {
            return numberText
        }
        if trimmedUnit == "€" || trimmedUnit == "$" || trimmedUnit == "£" {
            return "\(trimmedUnit)\(numberText)"
        }
        return "\(numberText) \(trimmedUnit)"
    }
}
