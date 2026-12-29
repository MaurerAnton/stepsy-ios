// SPDX-License-Identifier: GPL-3.0-only
// Models/UtilModels.swift - Core value types for steps, preferences, slots, and settings.

import Foundation

public enum UnitSystem: String, Codable, CaseIterable, Sendable {
    case metric
    case imperial
}

public enum ThemeMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark
}

public struct HistoryEntry: Codable, Equatable, Hashable, Sendable {
    public let date: String
    public let steps: Int

    public init(date: String, steps: Int) {
        self.date = date
        self.steps = steps
    }
}

public struct DayPartRow: Codable, Equatable, Sendable {
    public let date: String
    public let parts: [Int]

    public init(date: String, parts: [Int]) {
        self.date = date
        self.parts = parts
    }
}

public struct StepAdjustment: Codable, Equatable, Hashable, Sendable {
    public let minute: Int
    public let delta: Int

    public init(minute: Int, delta: Int) {
        self.minute = minute
        self.delta = delta
    }
}

public struct SlotDayRecord: Codable, Equatable, Sendable {
    public let date: String
    public let slots: [Int]

    public init(date: String, slots: [Int]) {
        self.date = date
        self.slots = slots
    }
}

public struct SlotEntry: Codable, Equatable, Hashable, Sendable {
    public let date: String
    public let slot: Int
    public let steps: Int

    public init(date: String, slot: Int, steps: Int) {
        self.date = date
        self.slot = slot
        self.steps = steps
    }
}

public struct AdjustmentEntry: Codable, Equatable, Hashable, Sendable {
    public let date: String
    public let minute: Int
    public let delta: Int

    public init(date: String, minute: Int, delta: Int) {
        self.date = date
        self.minute = minute
        self.delta = delta
    }
}

public struct DayStartRule: Equatable, Sendable {
    public var hour: Int
    public var prevHour: Int
    public var switchMs: Int64

    public init(hour: Int = 0, prevHour: Int = 0, switchMs: Int64 = 0) {
        self.hour = hour
        self.prevHour = prevHour
        self.switchMs = switchMs
    }
}

public enum BackupFormat: String, Codable, CaseIterable, Sendable {
    case full
    case csv
    case path
    case paseo
    case invalid
    case unsupported
}

public enum BackupImportOutcome: Equatable, Sendable {
    case imported(rows: Int, failed: Int, todaySteps: Int)
    case unsupported
    case failed
}

public enum PauseDurationOption: Equatable, Sendable {
    case minutes(Int)
    case customUntil(hour: Int, minute: Int)
    case indefinitely
}

public struct AppSettingsSnapshot: Codable, Equatable, Sendable {
    public var theme: String
    public var height: Int
    public var weight: Float
    public var stepLength: Float
    public var unitSystem: String
    public var dateFormat: String
    public var firstDayOfWeek: Int
    public var dayStartHour: Int
    public var vehicleFilterEnabled: Bool
    public var hourlyBreakdown: Bool
    public var backupLocationUri: String?
    public var backupFrequency: Int
    public var backupRetention: Int
    public var dailyGoalNotification: Bool
    public var dailyGoalTarget: Int
    public var dailyGoalNotificationProgressbar: Bool
    public var liveNotification: Bool
    public var encouragingNotifications: Bool
    public var encouragingThresholds: [Int]
    public var encouragingState: String
    public var milestoneNotificationsEnabled: Bool
    public var lastSeenAnnouncementVersion: Int
    public var starPromptHandled: Bool
    public var lastPromptShownMs: Int64
    public var hintsSeen: [String]
    public var hintsDisabled: Bool
    public var onboardingCompleted: Bool
    public var setupCardDismissed: [String]

    public init() {
        self.theme = "system"
        self.height = 180
        self.weight = 70.0
        self.stepLength = StepFormatters.estimatedStepLengthCm(heightCm: 180)
        self.unitSystem = UnitSystem.metric.rawValue
        self.dateFormat = "yyyy-MM-dd"
        self.firstDayOfWeek = 2
        self.dayStartHour = 0
        self.vehicleFilterEnabled = true
        self.hourlyBreakdown = true
        self.backupLocationUri = nil
        self.backupFrequency = 0
        self.backupRetention = 5
        self.dailyGoalNotification = false
        self.dailyGoalTarget = 10000
        self.dailyGoalNotificationProgressbar = true
        self.liveNotification = false
        self.encouragingNotifications = true
        self.encouragingThresholds = [85]
        self.encouragingState = ""
        self.milestoneNotificationsEnabled = true
        self.lastSeenAnnouncementVersion = 0
        self.starPromptHandled = false
        self.lastPromptShownMs = 0
        self.hintsSeen = []
        self.hintsDisabled = false
        self.onboardingCompleted = false
        self.setupCardDismissed = []
    }
}

public enum BackupRetentionPreset: Sendable {
    public static let presets: [(value: Int, label: String)] = [
        (0, "All"),
        (1, "1"),
        (2, "2"),
        (3, "3"),
        (4, "4"),
        (5, "5"),
    ]
}

public enum BackupFrequencyPreset: Sendable {
    public static let options: [(value: Int, label: String)] = [
        (0, "Disabled"),
        (1, "Daily"),
        (2, "Every 2 days"),
        (3, "Every 3 days"),
        (7, "Weekly"),
        (14, "Every 2 weeks"),
        (30, "Monthly"),
    ]

    public static func label(for value: Int) -> String {
        options.first(where: { $0.value == value })?.label ?? "\(value)"
    }
}
