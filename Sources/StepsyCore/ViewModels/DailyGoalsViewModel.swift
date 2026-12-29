// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/DailyGoalsViewModel.swift - Daily goal presets, custom target, and encouraging reminder sliders.

import Foundation
import Combine

@MainActor
public final class DailyGoalsViewModel: ObservableObject {
    private let env: AppEnvironment

    @Published public var goal: Int = 10000
    @Published public var steps: Int = 0
    @Published public var dailyGoalNotification: Bool = false
    @Published public var showProgressbarInNotification: Bool = true
    @Published public var encouragingNotifications: Bool = true
    @Published public var liveNotification: Bool = false

    @Published public var twoReminders: Bool = false
    @Published public var lowThreshold: Float = 0.50
    @Published public var highThreshold: Float = 0.85

    @Published public var showGoalDialog: Bool = false
    @Published public var showHelpDialog: Bool = false
    @Published public var showProgressChoiceDialog: Bool = false
    @Published public var showSoundAlertsDialog: Bool = false
    @Published public var toastMessage: String?

    public init(env: AppEnvironment) {
        self.env = env
    }

    public func load() {
        let p = env.preferences
        self.goal = p.dailyGoalTarget
        let today = StepFormatters.todayDateString(rule: p.dayStartRule)
        self.steps = p.date == today ? p.steps : env.database.getSumSteps(today, today)
        self.dailyGoalNotification = p.dailyGoalNotification
        self.showProgressbarInNotification = p.dailyGoalNotificationProgressbar
        self.encouragingNotifications = p.encouragingNotifications
        self.liveNotification = p.liveNotification

        let stored = p.encouragingThresholds.sorted().map { max(10, min(95, $0)) }
        let isTwo = stored.count >= 2
        let first = min(isTwo ? 90 : 95, max(10, stored.first ?? 50))
        let second = isTwo ? min(95, max(first + 5, stored[1])) : first
        self.twoReminders = isTwo
        self.lowThreshold = Float(first) / 100.0
        self.highThreshold = Float(second) / 100.0
    }

    public var goalPresets: [(value: Int, label: String)] {
        StepFormatters.goalPresets.map { val in
            if val == 0 {
                return (0, "Off")
            }
            return (val, StepFormatters.formatSteps(val))
        }
    }

    public var isPresetGoal: Bool {
        StepFormatters.goalPresets.contains(goal)
    }

    public var reminderSummary: String {
        let lowPct = Int((lowThreshold * 100.0).rounded())
        let highPct = Int((highThreshold * 100.0).rounded())
        if twoReminders {
            return "Reminders at \(lowPct)% and \(highPct)% of your daily goal"
        }
        return "Reminder at \(lowPct)% of your daily goal"
    }

    public var stepNotificationModeLabel: String {
        if liveNotification {
            return "Live notification (unstable)"
        }
        return showProgressbarInNotification ? "Step count + goal progress" : "Step count only"
    }

    public func setGoal(_ value: Int) {
        let clamped = max(0, min(999_999, value))
        env.preferences.dailyGoalTarget = clamped
        self.goal = clamped
        env.motionEngine.refreshCachedSettings()
        env.widgetCoordinator.resetCache()
    }

    public func setDailyGoalNotification(_ enabled: Bool) {
        env.preferences.dailyGoalNotification = enabled
        self.dailyGoalNotification = enabled
    }

    public func setEncouragingNotifications(_ enabled: Bool) {
        env.preferences.encouragingNotifications = enabled
        self.encouragingNotifications = enabled
        env.notificationEngine.invalidateEncouragingSettings()
    }

    public func setStepNotificationChoice(_ choice: Int) {
        switch choice {
        case 1:
            env.preferences.liveNotification = false
            env.preferences.dailyGoalNotificationProgressbar = false
            self.liveNotification = false
            self.showProgressbarInNotification = false
        case 2:
            env.preferences.liveNotification = false
            env.preferences.dailyGoalNotificationProgressbar = true
            self.liveNotification = false
            self.showProgressbarInNotification = true
        case 3:
            env.preferences.liveNotification = true
            env.preferences.dailyGoalNotificationProgressbar = false
            self.liveNotification = true
            self.showProgressbarInNotification = false
        default:
            break
        }
        env.motionEngine.refreshCachedSettings()
        showProgressChoiceDialog = false
    }

    public func selectReminderCount(two: Bool) {
        if two == twoReminders { return }
        twoReminders = two
        if two {
            lowThreshold = 0.50
            highThreshold = 0.85
        } else {
            lowThreshold = 0.85
            highThreshold = 0.85
        }
        commitReminders()
    }

    public func commitReminders() {
        let lowInt = max(1, min(99, Int((lowThreshold * 100.0).rounded())))
        let highInt = max(1, min(99, Int((highThreshold * 100.0).rounded())))
        let values: Set<Int> = twoReminders ? [lowInt, highInt] : [lowInt]
        env.preferences.encouragingThresholds = values
        env.notificationEngine.invalidateEncouragingSettings()
    }

    public func clampThresholds() {
        lowThreshold = max(0.10, min(0.95, lowThreshold))
        highThreshold = max(0.10, min(0.95, highThreshold))
        if twoReminders {
            if lowThreshold > highThreshold - 0.05 {
                lowThreshold = max(0.10, highThreshold - 0.05)
            }
            if highThreshold < lowThreshold + 0.05 {
                highThreshold = min(0.95, lowThreshold + 0.05)
            }
        }
    }

    public func sendSampleEncouragingNotification() {
        let target = max(1, goal)
        let current = min(steps, target - 1)
        if let item = env.notificationEngine.showEncouragingNotification(target: target, currentSteps: current, demo: true) {
            toastMessage = item.title
        } else {
            toastMessage = "Enable encouraging notifications first"
        }
    }

    public var sampleEncouragingPreview: String {
        let target = max(1, goal)
        let current = min(steps, target - 1)
        let pct = max(1, min(99, Int((Float(current) / Float(target) * 100.0).rounded(.towardZero))))
        let remaining = max(0, target - current)
        if pct >= 70 {
            return "So close! \(pct)% done, just \(StepFormatters.stepsFormatted(remaining)) to go."
        }
        return "Good start: \(pct)% of your goal done. \(StepFormatters.stepsFormatted(remaining)) to go."
    }
}
