// SPDX-License-Identifier: GPL-3.0-only
// Models/AchievementModels.swift - Personal records, milestones, and cached achievement payloads.

import Foundation

public struct DayRecord: Codable, Equatable, Sendable {
    public let date: String
    public let steps: Int

    public init(date: String, steps: Int) {
        self.date = date
        self.steps = steps
    }
}

public struct RangeRecord: Codable, Equatable, Sendable {
    public let steps: Int
    public let startDate: String
    public let endDate: String

    public init(steps: Int, startDate: String, endDate: String) {
        self.steps = steps
        self.startDate = startDate
        self.endDate = endDate
    }
}

public struct MonthRecord: Codable, Equatable, Sendable {
    public let yearMonth: String
    public let steps: Int

    public init(yearMonth: String, steps: Int) {
        self.yearMonth = yearMonth
        self.steps = steps
    }
}

public struct StreakRecord: Codable, Equatable, Sendable {
    public let days: Int
    public let startDate: String
    public let endDate: String

    public init(days: Int, startDate: String, endDate: String) {
        self.days = days
        self.startDate = startDate
        self.endDate = endDate
    }
}

public struct MilestoneRecord: Codable, Equatable, Sendable {
    public let milestone: Int
    public let date: String

    public init(milestone: Int, date: String) {
        self.milestone = milestone
        self.date = date
    }
}

public struct MilestoneAchievement: Codable, Equatable, Sendable {
    public let milestone: Int
    public let date: String
    public let isNew: Bool

    public init(milestone: Int, date: String, isNew: Bool) {
        self.milestone = milestone
        self.date = date
        self.isNew = isNew
    }
}

public struct AchievementResults: Codable, Equatable, Sendable {
    public var dailyGoal: Int
    public var firstDayOfWeek: Int
    public var firstDate: String?
    public var avgStepsPerDay: Int
    public var totalSteps: Int
    public var goalReachedDays: Int
    public var daysTracked: Int
    public var top3Days: [DayRecord]
    public var bestWeek: RangeRecord?
    public var bestMonth: MonthRecord?
    public var longestStreak: StreakRecord?
    public var milestones: [MilestoneRecord]

    public init(
        dailyGoal: Int,
        firstDayOfWeek: Int,
        firstDate: String?,
        avgStepsPerDay: Int,
        totalSteps: Int,
        goalReachedDays: Int,
        daysTracked: Int,
        top3Days: [DayRecord],
        bestWeek: RangeRecord?,
        bestMonth: MonthRecord?,
        longestStreak: StreakRecord?,
        milestones: [MilestoneRecord]
    ) {
        self.dailyGoal = dailyGoal
        self.firstDayOfWeek = firstDayOfWeek
        self.firstDate = firstDate
        self.avgStepsPerDay = avgStepsPerDay
        self.totalSteps = totalSteps
        self.goalReachedDays = goalReachedDays
        self.daysTracked = daysTracked
        self.top3Days = top3Days
        self.bestWeek = bestWeek
        self.bestMonth = bestMonth
        self.longestStreak = longestStreak
        self.milestones = milestones
    }

    public var hasData: Bool { firstDate != nil }

    public static func empty(goal: Int, firstDow: Int) -> AchievementResults {
        AchievementResults(
            dailyGoal: goal,
            firstDayOfWeek: firstDow,
            firstDate: nil,
            avgStepsPerDay: 0,
            totalSteps: 0,
            goalReachedDays: 0,
            daysTracked: 0,
            top3Days: [],
            bestWeek: nil,
            bestMonth: nil,
            longestStreak: nil,
            milestones: []
        )
    }
}
