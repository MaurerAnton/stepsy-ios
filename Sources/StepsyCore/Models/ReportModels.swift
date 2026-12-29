// SPDX-License-Identifier: GPL-3.0-only
// Models/ReportModels.swift - Report period, buckets, insights, metrics, and day series.

import Foundation

public enum ReportKind: String, Codable, CaseIterable, Sendable {
    case week
    case month
    case year
    case custom
}

public enum ReportBucket: String, Codable, Sendable {
    case day
    case week
    case month
}

public enum RecordScope: String, Codable, Equatable, Sendable {
    case year
    case ever
}

public struct ReportPeriod: Codable, Equatable, Hashable, Sendable {
    public let kind: ReportKind
    public let start: Date
    public let end: Date

    public init(kind: ReportKind, start: Date, end: Date) {
        self.kind = kind
        self.start = StepFormatters.startOfDayUTC(start)
        self.end = StepFormatters.startOfDayUTC(end)
    }

    public var days: Int {
        StepFormatters.daysBetween(start, end) + 1
    }

    public func contains(_ date: Date) -> Bool {
        let d = StepFormatters.startOfDayUTC(date)
        return d >= start && d <= end
    }

    public func previous() -> ReportPeriod {
        switch kind {
        case .week:
            return ReportPeriod.week(start: StepFormatters.addDays(start, -7))
        case .month:
            let comps = StepFormatters.utcCalendar.dateComponents([.year, .month], from: start)
            let ym = YearMonth(year: comps.year ?? 1970, month: comps.month ?? 1)
            return ReportPeriod.month(ym.previous())
        case .year:
            let y = StepFormatters.utcCalendar.component(.year, from: start)
            return ReportPeriod.year(y - 1)
        case .custom:
            let span = days
            return ReportPeriod(
                kind: .custom,
                start: StepFormatters.addDays(start, -span),
                end: StepFormatters.addDays(start, -1)
            )
        }
    }

    public func next() -> ReportPeriod {
        switch kind {
        case .week:
            return ReportPeriod.week(start: StepFormatters.addDays(start, 7))
        case .month:
            let comps = StepFormatters.utcCalendar.dateComponents([.year, .month], from: start)
            let ym = YearMonth(year: comps.year ?? 1970, month: comps.month ?? 1)
            return ReportPeriod.month(ym.next())
        case .year:
            let y = StepFormatters.utcCalendar.component(.year, from: start)
            return ReportPeriod.year(y + 1)
        case .custom:
            let span = days
            return ReportPeriod(
                kind: .custom,
                start: StepFormatters.addDays(end, 1),
                end: StepFormatters.addDays(end, span)
            )
        }
    }

    public static func week(start: Date) -> ReportPeriod {
        let s = StepFormatters.startOfDayUTC(start)
        return ReportPeriod(kind: .week, start: s, end: StepFormatters.addDays(s, 6))
    }

    public static func month(_ ym: YearMonth) -> ReportPeriod {
        ReportPeriod(kind: .month, start: ym.firstDay, end: ym.lastDay)
    }

    public static func year(_ y: Int) -> ReportPeriod {
        let start = StepFormatters.utcDate(year: y, month: 1, day: 1)
        let end = StepFormatters.utcDate(year: y, month: 12, day: 31)
        return ReportPeriod(kind: .year, start: start, end: end)
    }

    public static func containing(kind: ReportKind, date: Date, firstDow: DayOfWeek) -> ReportPeriod {
        let d = StepFormatters.startOfDayUTC(date)
        switch kind {
        case .week:
            let start = StepFormatters.previousOrSameWeekday(d, weekday: firstDow)
            return .week(start: start)
        case .month:
            let comps = StepFormatters.utcCalendar.dateComponents([.year, .month], from: d)
            return .month(YearMonth(year: comps.year ?? 1970, month: comps.month ?? 1))
        case .year:
            let y = StepFormatters.utcCalendar.component(.year, from: d)
            return .year(y)
        case .custom:
            return ReportPeriod(
                kind: .custom,
                start: StepFormatters.addDays(d, -6),
                end: d
            )
        }
    }
}

public struct DaySeries: Equatable, Sendable {
    public let firstDay: Date
    public let steps: [Int]
    private let prefixTotal: [Int64]
    private let prefixLogged: [Int]

    public init(firstDay: Date, steps: [Int]) {
        self.firstDay = StepFormatters.startOfDayUTC(firstDay)
        self.steps = steps
        var totals = [Int64](repeating: 0, count: steps.count + 1)
        var logged = [Int](repeating: 0, count: steps.count + 1)
        for i in steps.indices {
            totals[i + 1] = totals[i] + Int64(max(0, steps[i]))
            logged[i + 1] = logged[i] + (steps[i] >= 0 ? 1 : 0)
        }
        self.prefixTotal = totals
        self.prefixLogged = logged
    }

    public var isEmpty: Bool { steps.isEmpty }

    public var lastDay: Date {
        StepFormatters.addDays(firstDay, steps.count - 1)
    }

    public func date(at index: Int) -> Date {
        StepFormatters.addDays(firstDay, index)
    }

    private func idx(_ date: Date) -> Int {
        StepFormatters.daysBetween(firstDay, date)
    }

    public func stepsOn(_ date: Date) -> Int {
        let i = idx(date)
        guard i >= 0 && i < steps.count else { return -1 }
        return steps[i]
    }

    private func clamp(_ from: Date, _ to: Date) -> (Int, Int)? {
        if isEmpty { return nil }
        let a = max(0, idx(from))
        let b = min(steps.count - 1, idx(to))
        if a > b { return nil }
        return (a, b)
    }

    public func total(from: Date, to: Date) -> Int64 {
        guard let (a, b) = clamp(from, to) else { return 0 }
        return prefixTotal[b + 1] - prefixTotal[a]
    }

    public func logged(from: Date, to: Date) -> Int {
        guard let (a, b) = clamp(from, to) else { return 0 }
        return prefixLogged[b + 1] - prefixLogged[a]
    }

    public func extendedWith(day: Date, todaySteps: Int) -> DaySeries {
        let targetDay = StepFormatters.startOfDayUTC(day)
        if isEmpty {
            return todaySteps >= 0 ? DaySeries(firstDay: targetDay, steps: [todaySteps]) : self
        }
        if targetDay <= lastDay { return self }
        let gap = StepFormatters.daysBetween(lastDay, targetDay)
        var out = [Int](repeating: -1, count: steps.count + gap)
        for i in steps.indices {
            out[i] = steps[i]
        }
        if !out.isEmpty {
            out[out.count - 1] = todaySteps
        }
        return DaySeries(firstDay: firstDay, steps: out)
    }
}

public struct ReportBar: Codable, Equatable, Sendable {
    public let start: Date
    public let end: Date
    public let steps: Int64
    public let loggedDays: Int
    public let avgPerDay: Int
    public let inProgress: Bool

    public init(start: Date, end: Date, steps: Int64, loggedDays: Int, avgPerDay: Int, inProgress: Bool) {
        self.start = start
        self.end = end
        self.steps = steps
        self.loggedDays = loggedDays
        self.avgPerDay = avgPerDay
        self.inProgress = inProgress
    }
}

public struct PeriodDelta: Codable, Equatable, Sendable {
    public let percent: Int
    public let previous: ReportPeriod
    public let paceBased: Bool

    public init(percent: Int, previous: ReportPeriod, paceBased: Bool) {
        self.percent = percent
        self.previous = previous
        self.paceBased = paceBased
    }
}

public enum Insight: Codable, Equatable, Sendable {
    case vsPrevious(PeriodDelta)
    case sameAsPrevious(previous: ReportPeriod, paceBased: Bool)
    case bestYear(year: Int)
    case bestMonth(scope: RecordScope)
    case bestWeek(scope: RecordScope)
    case newLongestStreak(days: Int, ongoing: Bool)
    case topDay(date: Date, steps: Int, rank: Int)
    case activeWeekday(day: DayOfWeek)
    case goalAfterGap(date: Date, gapDays: Int?)
    case goalDays(met: Int, logged: Int)
}

public struct PeriodReport: Codable, Equatable, Sendable {
    public let period: ReportPeriod
    public let bucket: ReportBucket
    public let inProgress: Bool
    public let totalSteps: Int64
    public let loggedDays: Int
    public let expectedDays: Int
    public let avgPerDay: Int
    public let goal: Int
    public let goalDays: Int
    public let bestDay: BestDayRecord?
    public let longestGoalRun: Int
    public let bars: [ReportBar]
    public let insights: [Insight]

    public init(
        period: ReportPeriod,
        bucket: ReportBucket,
        inProgress: Bool,
        totalSteps: Int64,
        loggedDays: Int,
        expectedDays: Int,
        avgPerDay: Int,
        goal: Int,
        goalDays: Int,
        bestDay: BestDayRecord?,
        longestGoalRun: Int,
        bars: [ReportBar],
        insights: [Insight]
    ) {
        self.period = period
        self.bucket = bucket
        self.inProgress = inProgress
        self.totalSteps = totalSteps
        self.loggedDays = loggedDays
        self.expectedDays = expectedDays
        self.avgPerDay = avgPerDay
        self.goal = goal
        self.goalDays = goalDays
        self.bestDay = bestDay
        self.longestGoalRun = longestGoalRun
        self.bars = bars
        self.insights = insights
    }

    public var isEmpty: Bool {
        loggedDays == 0 || totalSteps == 0
    }

    public var barIndexOfToday: Int? {
        bars.firstIndex(where: { $0.inProgress })
    }
}

public struct BestDayRecord: Codable, Equatable, Sendable {
    public let date: Date
    public let steps: Int

    public init(date: Date, steps: Int) {
        self.date = date
        self.steps = steps
    }
}

public struct GoalRun: Codable, Equatable, Sendable {
    public let start: Date
    public let end: Date
    public let length: Int
    public let isRecord: Bool

    public init(start: Date, end: Date, length: Int, isRecord: Bool) {
        self.start = start
        self.end = end
        self.length = length
        self.isRecord = isRecord
    }
}

public struct DayPartStats: Codable, Equatable, Sendable {
    public let steps: [Int64]
    public let included: Int
    public let rowsInRange: Int

    public init(steps: [Int64], included: Int, rowsInRange: Int) {
        self.steps = steps
        self.included = included
        self.rowsInRange = rowsInRange
    }

    public var total: Int64 {
        steps.reduce(0, +)
    }

    public func share(part: Int) -> Float {
        guard part >= 0 && part < steps.count, total > 0 else { return 0 }
        return Float(steps[part]) / Float(total)
    }

    public var leader: Int? {
        guard total > 0 else { return nil }
        var bestIdx = 0
        var bestVal = steps[0]
        for i in 1..<steps.count {
            if steps[i] > bestVal {
                bestVal = steps[i]
                bestIdx = i
            }
        }
        return bestIdx
    }
}

public struct ReportBounds: Codable, Equatable, Sendable {
    public let firstDate: Date?
    public let today: Date

    public init(firstDate: Date?, today: Date) {
        self.firstDate = firstDate
        self.today = today
    }
}

public struct ReportContent: Equatable, Sendable {
    public let report: PeriodReport?
    public let milestones: [MilestoneRecord]
    public let parts: DayPartStats?

    public init(report: PeriodReport?, milestones: [MilestoneRecord], parts: DayPartStats?) {
        self.report = report
        self.milestones = milestones
        self.parts = parts
    }
}
