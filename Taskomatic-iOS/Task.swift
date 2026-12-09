//
//  Task.swift
//  Taskomatic-iOS
//
//  Task model (named TaskItem to avoid shadowing Swift.Task) plus search,
//  filtering, completion, and daily recurrence reconciliation helpers.
//

import Foundation

/// Filter options shown in the Task List segmented control.
nonisolated enum TaskFilter: Int, CaseIterable, Sendable {
    case pending = 0
    case completed = 1
    case all = 2
}

/// Represents a user's Taskomatic scheduled record stored in Firestore at
/// `users/{uid}/tasks/{id}`.
nonisolated struct TaskItem: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var title: String
    var details: String
    var scheduledDate: Date
    var isDailyRecurring: Bool
    var reminderEnabled: Bool
    var isCompleted: Bool
    var completedAt: Date?
    var calculationMode: TaskCalculationMode
    var baseQuantity: Double
    var unitLabel: String
    var percentageRate: Double
    var maxQuantity: Double?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        title: String,
        details: String = "",
        scheduledDate: Date = Date(),
        isDailyRecurring: Bool = false,
        reminderEnabled: Bool = false,
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        calculationMode: TaskCalculationMode = .normal,
        baseQuantity: Double = 1.0,
        unitLabel: String = "",
        percentageRate: Double = 0.0,
        maxQuantity: Double? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.details = details
        self.scheduledDate = scheduledDate
        self.isDailyRecurring = isDailyRecurring
        self.reminderEnabled = reminderEnabled
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.calculationMode = calculationMode
        self.baseQuantity = baseQuantity
        self.unitLabel = unitLabel
        self.percentageRate = percentageRate
        self.maxQuantity = maxQuantity
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// Consecutive missed days derived deterministically from `scheduledDate` and `referenceDate`.
    func missedDays(referenceDate: Date = Date(), timeZone: TimeZone = .current) -> Int {
        CumulativeTaskCalculator.consecutiveMissedDays(
            scheduledDate: scheduledDate,
            isCompleted: isCompleted,
            referenceDate: referenceDate,
            timeZone: timeZone
        )
    }

    /// Current calculated target quantity for this task.
    func calculatedQuantity(referenceDate: Date = Date(), timeZone: TimeZone = .current) -> Double {
        let misses = missedDays(referenceDate: referenceDate, timeZone: timeZone)
        return (try? CumulativeTaskCalculator.calculate(
            mode: calculationMode,
            base: baseQuantity,
            missedDays: misses,
            percentageRate: percentageRate,
            maxQuantity: maxQuantity
        )) ?? baseQuantity
    }

    /// Formatted calculated quantity string (e.g. "€4" or "45 min").
    func formattedQuantity(referenceDate: Date = Date(), timeZone: TimeZone = .current) -> String {
        let amount = calculatedQuantity(referenceDate: referenceDate, timeZone: timeZone)
        return CumulativeTaskCalculator.format(amount: amount, unit: unitLabel)
    }

    /// Marks the task complete (full completion only; resets misses and forgives excess).
    /// Also supports uncompleting a non-recurring or same-day task.
    func toggledCompletion(at now: Date = Date()) -> TaskItem {
        var copy = self
        if copy.isCompleted {
            copy.isCompleted = false
            copy.completedAt = nil
        } else {
            copy.isCompleted = true
            copy.completedAt = now
        }
        copy.updatedAt = now
        return copy
    }

    /// Reconciles a daily recurring task when a new calendar day has begun after `completedAt`.
    /// Sets `scheduledDate` to the day after `completedAt` (preserving time of day) and
    /// marks `isCompleted = false` so missed days are derived cleanly without double counting.
    func reconciledForNewDay(referenceDate: Date = Date(), timeZone: TimeZone = .current) -> TaskItem {
        guard isDailyRecurring, isCompleted, let completedAt else {
            return self
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone

        let completedDay = calendar.startOfDay(for: completedAt)
        let today = calendar.startOfDay(for: referenceDate)

        // Still on the same day it was completed -> stay completed for today.
        guard today > completedDay else {
            return self
        }

        var copy = self
        let timeComponents = calendar.dateComponents([.hour, .minute, .second], from: scheduledDate)
        if let nextDay = calendar.date(byAdding: .day, value: 1, to: completedDay),
           let nextScheduled = calendar.date(
               bySettingHour: timeComponents.hour ?? 9,
               minute: timeComponents.minute ?? 0,
               second: timeComponents.second ?? 0,
               of: nextDay
           ) {
            copy.scheduledDate = nextScheduled
        } else if let nextDay = calendar.date(byAdding: .day, value: 1, to: completedDay) {
            copy.scheduledDate = nextDay
        }
        copy.isCompleted = false
        copy.completedAt = nil
        copy.updatedAt = referenceDate
        return copy
    }

    /// Matches search query against title, description, or formatted scheduled date.
    func matches(query: String, timeZone: TimeZone = .current, locale: Locale = .current) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }

        let lowered = trimmed.lowercased()
        if title.lowercased().contains(lowered) || details.lowercased().contains(lowered) {
            return true
        }

        // Match against ISO date (yyyy-MM-dd) and localized medium date/short time.
        let isoFormatter = DateFormatter()
        isoFormatter.calendar = Calendar(identifier: .gregorian)
        isoFormatter.timeZone = timeZone
        isoFormatter.dateFormat = "yyyy-MM-dd HH:mm"

        let displayFormatter = DateFormatter()
        displayFormatter.timeZone = timeZone
        displayFormatter.locale = locale
        displayFormatter.dateStyle = .medium
        displayFormatter.timeStyle = .short

        return isoFormatter.string(from: scheduledDate).lowercased().contains(lowered)
            || displayFormatter.string(from: scheduledDate).lowercased().contains(lowered)
    }

    /// Filters and sorts tasks by completion filter and search query.
    static func filterAndSearch(
        tasks: [TaskItem],
        filter: TaskFilter,
        query: String,
        referenceDate: Date = Date(),
        timeZone: TimeZone = .current
    ) -> [TaskItem] {
        let reconciled = tasks.map { $0.reconciledForNewDay(referenceDate: referenceDate, timeZone: timeZone) }

        return reconciled.filter { task in
            let matchesFilter: Bool
            switch filter {
            case .pending: matchesFilter = !task.isCompleted
            case .completed: matchesFilter = task.isCompleted
            case .all: matchesFilter = true
            }
            return matchesFilter && task.matches(query: query, timeZone: timeZone)
        }
        .sorted { lhs, rhs in
            if lhs.isCompleted != rhs.isCompleted {
                return !lhs.isCompleted
            }
            return lhs.scheduledDate < rhs.scheduledDate
        }
    }
}
