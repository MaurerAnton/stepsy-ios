// SPDX-License-Identifier: GPL-3.0-only
// Models/HomeModels.swift - Home dashboard selection, summaries, charts, hourly data, and hints.

import Foundation

public enum StepRange: String, Codable, CaseIterable, Hashable, Sendable {
    case today = "TODAY"
    case week = "WEEK"
    case month = "MONTH"
    case seven = "7 DAYS"
    case thirty = "30 DAYS"
    case all = "ALL TIME"

    public var label: String {
        switch self {
        case .today: return "Today"
        case .week: return "Week"
        case .month: return "Month"
        case .seven: return "7 days"
        case .thirty: return "30 days"
        case .all: return "All time"
        }
    }

    public var header: String {
        switch self {
        case .today: return "Today"
        case .week: return "This week"
        case .month: return "This month"
        case .seven: return "Past 7 days"
        case .thirty: return "Past 30 days"
        case .all: return "Overall"
        }
    }
}

public enum Selection: Codable, Equatable, Hashable, Sendable {
    case range(StepRange)
    case year(Int)
    case month(year: Int, month: Int)

    public var title: String {
        switch self {
        case .range(let r): return r.label
        case .year(let y): return "Year \(y)"
        case .month(let y, let m): return "\(y)-\(String(format: "%02d", m))"
        }
    }
}

public enum ChartView: String, Codable, CaseIterable, Sendable {
    case hourly = "hourly"
    case daily = "daily"
    case monthly = "monthly"
}

public struct FilterVisibility: Codable, Equatable, Sendable {
    public var years: Bool
    public var ranges: Set<StepRange>

    public init(years: Bool = true, ranges: Set<StepRange> = Set(StepRange.allCases)) {
        self.years = years
        self.ranges = ranges
    }
}

public struct HomeSummary: Equatable, Sendable {
    public let header: String
    public let steps: Int
    public let avg: Int?
    public let distance: Float
    public let kcal: Int
    public let goalDays: Int

    public init(header: String, steps: Int, avg: Int?, distance: Float, kcal: Int, goalDays: Int = 0) {
        self.header = header
        self.steps = steps
        self.avg = avg
        self.distance = distance
        self.kcal = kcal
        self.goalDays = goalDays
    }
}

public struct HomeChartData: Equatable, Sendable {
    public let header: String
    public let range: String
    public let values: [Int]
    public let labels: [String]
    public let dates: [Date]
    public let past7: Bool
    public let weekdayAverages: Bool

    public init(
        header: String,
        range: String,
        values: [Int],
        labels: [String],
        dates: [Date],
        past7: Bool,
        weekdayAverages: Bool = false
    ) {
        self.header = header
        self.range = range
        self.values = values
        self.labels = labels
        self.dates = dates
        self.past7 = past7
        self.weekdayAverages = weekdayAverages
    }
}

public struct MonthlyChartData: Equatable, Sendable {
    public let header: String
    public let labels: [String]
    public let totals: [Int64]
    public let dayCounts: [Int]
    public let months: [YearMonth]
    public let todayIndex: Int
    public let todayDbSteps: Int

    public init(
        header: String,
        labels: [String],
        totals: [Int64],
        dayCounts: [Int],
        months: [YearMonth],
        todayIndex: Int,
        todayDbSteps: Int
    ) {
        self.header = header
        self.labels = labels
        self.totals = totals
        self.dayCounts = dayCounts
        self.months = months
        self.todayIndex = todayIndex
        self.todayDbSteps = todayDbSteps
    }

    public func values(liveSteps: Int) -> [Int] {
        totals.enumerated().map { idx, total in
            let adjusted: Int64
            if idx == todayIndex {
                adjusted = max(0, total - Int64(todayDbSteps) + Int64(liveSteps))
            } else {
                adjusted = total
            }
            let count = dayCounts[idx]
            return count > 0 ? Int(adjusted / Int64(count)) : 0
        }
    }
}

public struct HourlyPoint: Codable, Equatable, Sendable {
    public let minute: Int
    public let value: Int

    public init(minute: Int, value: Int) {
        self.minute = minute
        self.value = value
    }
}

public struct HourlyDay: Equatable, Sendable {
    public let date: String
    public let slots: [Int]
    public let adjustments: [StepAdjustment]
    public let points: [HourlyPoint]
    public let untimed: Int
    public let partial: Bool
    public let hasData: Bool
    public let startMinute: Int
    public let endMinute: Int
    public let total: Int
    public let dbTotal: Int
    public let beforeEra: Bool

    public init(
        date: String,
        slots: [Int],
        adjustments: [StepAdjustment],
        points: [HourlyPoint],
        untimed: Int,
        partial: Bool,
        hasData: Bool,
        startMinute: Int,
        endMinute: Int,
        total: Int,
        dbTotal: Int,
        beforeEra: Bool = false
    ) {
        self.date = date
        self.slots = slots
        self.adjustments = adjustments
        self.points = points
        self.untimed = untimed
        self.partial = partial
        self.hasData = hasData
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.total = total
        self.dbTotal = dbTotal
        self.beforeEra = beforeEra
    }
}

public struct HourlyAverage: Equatable, Sendable {
    public let points: [HourlyPoint]
    public let included: Int
    public let days: Int
    public let excluded: Int

    public init(points: [HourlyPoint], included: Int, days: Int, excluded: Int) {
        self.points = points
        self.included = included
        self.days = days
        self.excluded = excluded
    }
}

public enum HintKind: String, Codable, CaseIterable, Sendable {
    case heroSwipe = "hero_swipe"
    case calendarMonth = "calendar_month"
    case stepCount = "step_count"
}

public enum AnnouncementKind: String, Codable, Sendable {
    case announcement
    case star
}
