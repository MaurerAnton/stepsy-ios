// SPDX-License-Identifier: GPL-3.0-only
// Notifications/GoalNotificationEngine.swift - Daily goal, encouraging reminder, and milestone alert rules.

import Foundation

public struct LocalNotificationItem: Equatable, Sendable {
    public let id: Int
    public let channel: String
    public let title: String
    public let body: String
    public let category: String

    public init(id: Int, channel: String, title: String, body: String, category: String) {
        self.id = id
        self.channel = channel
        self.title = title
        self.body = body
        self.category = category
    }
}

public enum NotificationChannels {
    public static let goal = "daily_goal_notifications"
    public static let reminders = "encouraging_reminders"
    public static let milestone = "com.nvllz.stepsy.MILESTONE_CHANNEL_ID"
    public static let liveSteps = "com.nvllz.stepsy.STEP_CHANNEL_ID"
    public static let liveUpdate = "com.nvllz.stepsy.LIVE_UPDATE_CHANNEL_ID"
    public static let countingPaused = "com.nvllz.stepsy.PAUSE_CHANNEL_ID"

    public static let channelDefinitions: [(id: String, name: String, description: String)] = [
        (goal, "Goal reached", "A hit when you reach your daily step goal"),
        (reminders, "Encouraging reminders", "Get reminded as you close in on your goal"),
        (milestone, "Milestones", "Get notified when you reach step milestones"),
        (liveSteps, "Step progress", "Today's step count"),
        (liveUpdate, "Live step count", "Step count shown in the status bar while you walk"),
        (countingPaused, "Counting paused", "Notify when step counting is paused"),
    ]
}

public final class GoalNotificationEngine {
    public static let dailyGoalNotificationId = 1001
    public static let encouragingNotificationId = 1002
    public static let maxEncouragingPerDay = 2

    private let preferences: AppPreferences
    private let nowProvider: () -> Date
    private var stateDay: String?
    private var sentToday: Int = 0
    private var sentThresholds: Set<Int> = []
    private var cachedThresholds: Set<Int>?
    public private(set) var recordedNotifications: [LocalNotificationItem] = []

    public init(preferences: AppPreferences, nowProvider: @escaping () -> Date = { Date() }) {
        self.preferences = preferences
        self.nowProvider = nowProvider
    }

    private func todayString() -> String {
        let nowMs = Int64(nowProvider().timeIntervalSince1970 * 1000.0)
        return StepFormatters.todayDateString(rule: preferences.dayStartRule, nowMs: nowMs)
    }

    public func showDailyGoalNotification(target: Int) -> LocalNotificationItem? {
        guard preferences.dailyGoalNotification else { return nil }
        let targetString = StepFormatters.stepsFormatted(target)
        let item = LocalNotificationItem(
            id: Self.dailyGoalNotificationId,
            channel: NotificationChannels.goal,
            title: "🎉 You Hit Your Goal!",
            body: "You reached your step goal of \(targetString)!",
            category: "daily_goal"
        )
        recordedNotifications.append(item)
        return item
    }

    public func showEncouragingNotification(target: Int, currentSteps: Int, demo: Bool = false) -> LocalNotificationItem? {
        guard preferences.encouragingNotifications, target > 0 else { return nil }
        let progressPercentage = Int((Float(currentSteps) / Float(target) * 100.0).rounded(.towardZero))
        if demo {
            let clamped = max(1, min(99, progressPercentage))
            return sendEncouragingNotification(target: target, currentSteps: currentSteps, progressPercentage: clamped)
        }
        if progressPercentage >= 100 { return nil }
        syncDayState()
        if sentToday >= Self.maxEncouragingPerDay { return nil }
        let crossed = thresholds().filter { progressPercentage >= $0 && !sentThresholds.contains($0) }
        if crossed.isEmpty { return nil }
        sentThresholds.formUnion(crossed)
        sentToday += 1
        persistDayState()
        return sendEncouragingNotification(target: target, currentSteps: currentSteps, progressPercentage: progressPercentage)
    }

    public func invalidateEncouragingSettings() {
        cachedThresholds = nil
    }

    private func thresholds() -> Set<Int> {
        if let cached = cachedThresholds { return cached }
        let loaded = preferences.encouragingThresholds
        cachedThresholds = loaded
        return loaded
    }

    private func syncDayState() {
        let today = todayString()
        if stateDay == today { return }
        stateDay = today
        sentToday = 0
        sentThresholds.removeAll()
        let parts = preferences.encouragingState.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 3 && parts[0] == today {
            sentToday = Int(parts[1]) ?? 0
            sentThresholds = Set(parts[2].split(separator: ",").compactMap { Int($0) })
        }
    }

    private func persistDayState() {
        guard let day = stateDay else { return }
        let joined = sentThresholds.sorted().map { "\($0)" }.joined(separator: ",")
        preferences.encouragingState = "\(day)|\(sentToday)|\(joined)"
    }

    private func sendEncouragingNotification(target: Int, currentSteps: Int, progressPercentage: Int) -> LocalNotificationItem {
        let percentStr = "\(progressPercentage)%"
        let remaining = max(0, target - currentSteps)
        let leftStr = StepFormatters.stepsFormatted(remaining)
        let body: String
        if progressPercentage >= 70 {
            body = "So close! \(percentStr) done, just \(leftStr) to go."
        } else {
            body = "Good start: \(percentStr) of your goal done. \(leftStr) to go."
        }
        let item = LocalNotificationItem(
            id: Self.encouragingNotificationId,
            channel: NotificationChannels.reminders,
            title: "Keep going!",
            body: body,
            category: "encouraging"
        )
        recordedNotifications.append(item)
        return item
    }

    public func showMilestoneNotification(milestone: Int64) -> LocalNotificationItem {
        let badge = StepFormatters.milestoneBadge(Int(milestone))
        let shortMilestone = StepFormatters.formatShortSteps(milestone)
        let fullMilestone = StepFormatters.formatStepsLong(milestone)
        let notificationId = 5000 + min(50_000, Int(milestone / 1000))
        let item = LocalNotificationItem(
            id: notificationId,
            channel: NotificationChannels.milestone,
            title: "\(badge) \(shortMilestone) reached!",
            body: "That's \(fullMilestone) steps in total!\nKeep going.",
            category: "milestone"
        )
        recordedNotifications.append(item)
        return item
    }

    public func resetEncouragingNotificationFlags() {
        stateDay = nil
        sentToday = 0
        sentThresholds.removeAll()
        cachedThresholds = nil
        preferences.encouragingState = ""
    }
}
