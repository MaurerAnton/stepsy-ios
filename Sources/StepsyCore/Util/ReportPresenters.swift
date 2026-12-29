// SPDX-License-Identifier: GPL-3.0-only
// Util/ReportPresenters.swift - Insight text formatting, rhythm headlines, calendar matrices, and streak helpers.

import Foundation

public enum ReportPresenters {
    public static func insightText(_ insight: Insight, dateFormat: String) -> String {
        switch insight {
        case .vsPrevious(let delta):
            let pct = delta.percent
            let pctText = pct > 0 ? "+\(pct)%" : "\(pct)%"
            let prev = previousPeriodName(delta.previous)
            if delta.paceBased {
                return "\(pctText) vs \(prev) at this point"
            }
            return "\(pctText) vs \(prev)"
        case .sameAsPrevious(let previous, let paceBased):
            let prev = previousPeriodName(previous)
            return paceBased ? "About the same as \(prev) at this point" : "About the same as \(prev)"
        case .bestYear:
            return "Your best year so far"
        case .bestMonth(let scope):
            return scope == .ever ? "Your best month so far" : "Your best month this year"
        case .bestWeek(let scope):
            return scope == .ever ? "Your best week so far" : "Your best week this year"
        case .newLongestStreak(let days, let ongoing):
            let streak = StepFormatters.daysWithCount(days)
            return ongoing ? "New longest goal streak: \(streak) and counting" : "New longest goal streak: \(streak)"
        case .topDay(let date, _, let rank):
            let label = StepFormatters.formatDate(date, pattern: dateFormat)
            return "\(label) was your #\(rank) best day ever"
        case .activeWeekday(let day):
            return "Your most active weekday is \(day.fullName)"
        case .goalAfterGap(_, let gapDays):
            guard let gap = gapDays else {
                return "First day you reached your goal"
            }
            let gapText: String
            if gap >= 14 {
                let weeks = Int((Double(gap) / 7.0).rounded())
                gapText = abs(weeks) == 1 ? "\(weeks) week" : "\(weeks) weeks"
            } else {
                gapText = StepFormatters.daysWithCount(gap)
            }
            return "First goal day in \(gapText)"
        case .goalDays(let met, let logged):
            return "Goal reached on \(met) of \(logged) days"
        }
    }

    public static func previousPeriodName(_ period: ReportPeriod) -> String {
        switch period.kind {
        case .week: return "last week"
        case .month: return "last month"
        case .year: return "last year"
        case .custom:
            return period.days == 1 ? "the previous day" : "the previous \(period.days) days"
        }
    }

    public static func rhythmHeadline(stats: DayPartStats) -> String {
        guard let leader = stats.leader, stats.share(part: leader) >= 0.35 else {
            return "You walk evenly through the day"
        }
        switch leader {
        case 0: return "You mostly walk at night"
        case 1: return "You mostly walk in the morning"
        case 2: return "You mostly walk in the afternoon"
        default: return "You mostly walk in the evening"
        }
    }

    public static func rhythmCoverage(stats: DayPartStats) -> String? {
        if stats.included < stats.rowsInRange {
            return "\(stats.included) of \(stats.rowsInRange) days with hourly data"
        }
        return nil
    }

    public static func weekLabel(start: Date, end: Date) -> String {
        let sDay = StepFormatters.utcCalendar.component(.day, from: start)
        let eDay = StepFormatters.utcCalendar.component(.day, from: end)
        if start == end { return "\(sDay)" }
        return "\(sDay)–\(eDay)"
    }

    public static func weekdayShortLabels(firstDow: DayOfWeek) -> [String] {
        (0..<7).map { firstDow.adding(days: $0).shortName }
    }

    public static func reportNavigationLabel(period: ReportPeriod, dateFormat: String) -> String {
        switch period.kind {
        case .month:
            let c = StepFormatters.utcCalendar.dateComponents([.year, .month], from: period.start)
            return StepFormatters.monthTitle(year: c.year ?? 1970, month: c.month ?? 1)
        case .year:
            let y = StepFormatters.utcCalendar.component(.year, from: period.start)
            return "Year \(y)"
        default:
            let s = StepFormatters.formatDate(period.start, pattern: dateFormat)
            let e = StepFormatters.formatDate(period.end, pattern: dateFormat)
            return "\(s) – \(e)"
        }
    }

    public static func currentStreakDates(heat: [Date: Float], today: Date) -> Set<Date> {
        var d = (heat[today] ?? 0) >= 1.0 ? today : StepFormatters.addDays(today, -1)
        var result: Set<Date> = []
        while (heat[d] ?? 0) >= 1.0 {
            result.insert(d)
            d = StepFormatters.addDays(d, -1)
            if result.count > 3650 { break }
        }
        return result.count > 1 ? result : []
    }

    public static func lapDaysMap(dayTotals: [Date: Int], goal: Int, today: Date, todaySteps: Int) -> [Date: Float] {
        if goal <= 0 { return [:] }
        var laps: [Date: Float] = [:]
        for (d, v) in dayTotals {
            let ratio = Float(v) / Float(goal)
            if ratio >= 1.0 {
                laps[d] = ratio
            }
        }
        let todayPct = Int(Int64(todaySteps) * 100 / Int64(goal))
        if todayPct >= 100 {
            laps[today] = Float(todayPct) / 100.0
        }
        return laps
    }

    public static func goalMultiplierText(base: Int, goal: Int) -> String? {
        guard goal > 0 else { return nil }
        let ratio = Double(base) / Double(goal)
        guard ratio >= 2.0 else { return nil }
        return String(format: "%.1f×", ratio)
    }

    public static func daysSinceFirst(_ firstDate: String?, to milestoneDate: String) -> Int? {
        guard let first = firstDate, let f = StepFormatters.parseDate(first), let m = StepFormatters.parseDate(milestoneDate) else {
            return nil
        }
        return StepFormatters.daysBetween(f, m) + 1
    }
}

public struct CalendarDayCell: Equatable, Hashable, Sendable {
    public let day: Int
    public let date: Date
    public let inCurrentMonth: Bool
    public let enabled: Bool
    public let heat: Float
    public let goalMet: Bool
    public let lapCount: Int
    public let inStreak: Bool
}

public enum MonthCalendarBuilder {
    public static func buildGrid(
        year: Int,
        month: Int,
        firstDayOfWeek: DayOfWeek,
        minDate: Date,
        maxDate: Date,
        heat: [Date: Float],
        laps: [Date: Float],
        streak: Set<Date>
    ) -> (leadingBlanks: Int, cells: [CalendarDayCell]) {
        let ym = YearMonth(year: year, month: month)
        let firstWeekday = DayOfWeek.fromCalendarDay(StepFormatters.utcCalendar.component(.weekday, from: ym.firstDay)).isoWeekday
        let targetIso = firstDayOfWeek.isoWeekday
        let leading = (firstWeekday - targetIso + 7) % 7
        var cells: [CalendarDayCell] = []
        for day in 1...ym.lengthOfMonth {
            let d = ym.atDay(day)
            let h = heat[d] ?? 0
            let lap = Int(laps[d] ?? 0)
            cells.append(CalendarDayCell(
                day: day,
                date: d,
                inCurrentMonth: true,
                enabled: d >= minDate && d <= maxDate,
                heat: h,
                goalMet: h >= 1.0,
                lapCount: lap,
                inStreak: streak.contains(d)
            ))
        }
        return (leading, cells)
    }
}
