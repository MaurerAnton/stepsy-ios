// SPDX-License-Identifier: GPL-3.0-only
// Reports/ReportCompute.swift - Period report computation, milestones, goal runs, deltas, insights, and day parts.

import Foundation

public enum ReportCompute {
    public static let minRecordWeeksEver = 8
    public static let minRecordWeeksYear = 4
    public static let minRecordMonths = 3
    public static let gapDays = 14
    public static let minStreak = 3
    public static let maxInsights = 3

    public static func bucketFor(_ period: ReportPeriod) -> ReportBucket {
        switch period.kind {
        case .week: return .day
        case .month: return .week
        case .year: return .month
        case .custom:
            if period.days <= 14 { return .day }
            if period.days <= 120 { return .week }
            return .month
        }
    }

    public static func build(
        series: DaySeries,
        period: ReportPeriod,
        today: Date,
        goal: Int,
        firstDow: DayOfWeek
    ) -> PeriodReport {
        let todayDay = StepFormatters.startOfDayUTC(today)
        let inProgress = period.start <= todayDay && period.end >= todayDay
        let total = series.total(from: period.start, to: period.end)
        let logged = series.logged(from: period.start, to: period.end)
        let bucket = bucketFor(period)
        let spanEnd = period.end > todayDay ? todayDay : period.end
        let firstDay = series.isEmpty ? period.start : max(period.start, series.firstDay)
        let expected = spanEnd < firstDay ? 0 : (StepFormatters.daysBetween(firstDay, spanEnd) + 1)

        var best: BestDayRecord?
        var goalDays = 0
        var d = period.start
        while d <= spanEnd {
            let v = series.stepsOn(d)
            if v >= 0 {
                if best == nil || v > (best?.steps ?? 0) {
                    best = BestDayRecord(date: d, steps: v)
                }
                if goal > 0 && v >= goal {
                    goalDays += 1
                }
            }
            d = StepFormatters.addDays(d, 1)
        }

        let runs = goalRuns(series: series, goal: goal)
        let longestInPeriod = runs
            .filter { $0.end >= period.start && $0.start <= spanEnd }
            .map { StepFormatters.daysBetween(max($0.start, period.start), min($0.end, spanEnd)) + 1 }
            .max() ?? 0

        let barList = bars(series: series, period: period, bucket: bucket, today: todayDay, firstDow: firstDow)
        let insightList = insights(
            series: series,
            period: period,
            today: todayDay,
            goal: goal,
            firstDow: firstDow,
            inProgress: inProgress,
            goalDays: goalDays,
            logged: logged,
            runs: runs
        )

        return PeriodReport(
            period: period,
            bucket: bucket,
            inProgress: inProgress,
            totalSteps: total,
            loggedDays: logged,
            expectedDays: expected,
            avgPerDay: logged > 0 ? Int(total / Int64(logged)) : 0,
            goal: goal,
            goalDays: goalDays,
            bestDay: best,
            longestGoalRun: longestInPeriod,
            bars: barList,
            insights: insightList
        )
    }

    public static func milestones(series: DaySeries, period: ReportPeriod) -> [MilestoneRecord] {
        if series.isEmpty { return [] }
        let targets = StepFormatters.milestones
        var out: [MilestoneRecord] = []
        var next = 0
        var total: Int64 = 0
        for i in series.steps.indices {
            total += Int64(max(0, series.steps[i]))
            let d = StepFormatters.addDays(series.firstDay, i)
            while next < targets.count && total >= targets[next] {
                if period.contains(d) {
                    out.append(MilestoneRecord(milestone: Int(targets[next]), date: StepFormatters.dateString(from: d)))
                }
                next += 1
            }
            if next >= targets.count { break }
        }
        return out
    }

    private static func bars(
        series: DaySeries,
        period: ReportPeriod,
        bucket: ReportBucket,
        today: Date,
        firstDow: DayOfWeek
    ) -> [ReportBar] {
        var out: [ReportBar] = []
        let weekEndDow = firstDow.adding(days: -1)
        var a = period.start
        while a <= period.end {
            let b: Date
            switch bucket {
            case .day:
                b = a
            case .week:
                let weekBoundary = StepFormatters.nextOrSameWeekday(a, weekday: weekEndDow)
                b = min(period.end, weekBoundary)
            case .month:
                let ym = YearMonth(date: a)
                b = min(period.end, ym.lastDay)
            }
            let t = series.total(from: a, to: b)
            let l = series.logged(from: a, to: b)
            let avg = l > 0 ? Int(t / Int64(l)) : 0
            let prog = a <= today && b >= today
            out.append(ReportBar(start: a, end: b, steps: t, loggedDays: l, avgPerDay: avg, inProgress: prog))
            a = StepFormatters.addDays(b, 1)
        }
        return out
    }

    public static func delta(series: DaySeries, period: ReportPeriod, today: Date) -> PeriodDelta? {
        let prev = period.previous()
        let todayDay = StepFormatters.startOfDayUTC(today)
        let inProgress = period.start <= todayDay && period.end >= todayDay
        let curEnd: Date
        let prevEnd: Date
        if inProgress {
            let n = StepFormatters.daysBetween(period.start, todayDay)
            if n < 2 { return nil }
            curEnd = StepFormatters.addDays(period.start, n - 1)
            prevEnd = min(prev.end, StepFormatters.addDays(prev.start, n - 1))
        } else {
            curEnd = period.end
            prevEnd = prev.end
        }
        let curLogged = series.logged(from: period.start, to: curEnd)
        let prevLogged = series.logged(from: prev.start, to: prevEnd)
        let prevSpan = StepFormatters.daysBetween(prev.start, prevEnd) + 1
        let minPrevLogged = max(1, Int(ceil(Double(prevSpan) * 0.5)))
        if curLogged == 0 || prevLogged < minPrevLogged { return nil }
        let cur = Double(series.total(from: period.start, to: curEnd)) / Double(curLogged)
        let old = Double(series.total(from: prev.start, to: prevEnd)) / Double(prevLogged)
        if old <= 0.0 { return nil }
        let pct = Int((((cur - old) / old) * 100.0).rounded())
        if abs(pct) >= 1000 { return nil }
        return PeriodDelta(percent: pct, previous: prev, paceBased: inProgress)
    }

    public static func goalRuns(series: DaySeries, goal: Int) -> [GoalRun] {
        if goal <= 0 || series.isEmpty { return [] }
        var runs: [GoalRun] = []
        var maxLen = 0
        var runStart = -1

        func close(endIdx: Int) {
            guard runStart >= 0 else { return }
            let len = endIdx - runStart + 1
            runs.append(GoalRun(
                start: StepFormatters.addDays(series.firstDay, runStart),
                end: StepFormatters.addDays(series.firstDay, endIdx),
                length: len,
                isRecord: len > maxLen && len >= minStreak
            ))
            if len > maxLen { maxLen = len }
            runStart = -1
        }

        for i in series.steps.indices {
            if series.steps[i] >= goal {
                if runStart < 0 { runStart = i }
            } else {
                close(endIdx: i - 1)
            }
        }
        close(endIdx: series.steps.count - 1)
        return runs
    }

    private struct Bucketed {
        let start: Date
        let total: Int64
    }

    private static func completeWeeks(series: DaySeries, today: Date, firstDow: DayOfWeek) -> [Bucketed] {
        if series.isEmpty { return [] }
        var out: [Bucketed] = []
        let yesterday = StepFormatters.addDays(today, -1)
        var w = StepFormatters.nextOrSameWeekday(series.firstDay, weekday: firstDow)
        while StepFormatters.addDays(w, 6) <= yesterday {
            out.append(Bucketed(start: w, total: series.total(from: w, to: StepFormatters.addDays(w, 6))))
            w = StepFormatters.addDays(w, 7)
        }
        return out
    }

    private static func completeMonths(series: DaySeries, today: Date) -> [Bucketed] {
        if series.isEmpty { return [] }
        var out: [Bucketed] = []
        let yesterday = StepFormatters.addDays(today, -1)
        let firstYm = YearMonth(date: series.firstDay)
        let firstDayOfMonth = StepFormatters.utcCalendar.component(.day, from: series.firstDay)
        var m = firstDayOfMonth == 1 ? firstYm : firstYm.next()
        while m.lastDay <= yesterday {
            out.append(Bucketed(start: m.firstDay, total: series.total(from: m.firstDay, to: m.lastDay)))
            m = m.next()
        }
        return out
    }

    private static func completeYears(series: DaySeries, today: Date) -> [Bucketed] {
        if series.isEmpty { return [] }
        var out: [Bucketed] = []
        let firstComps = StepFormatters.utcCalendar.dateComponents([.year, .month, .day], from: series.firstDay)
        let startsYear = firstComps.month == 1 && firstComps.day == 1
        var y = startsYear ? (firstComps.year ?? 1970) : (firstComps.year ?? 1970) + 1
        while StepFormatters.utcDate(year: y, month: 12, day: 31) < today {
            let s = StepFormatters.utcDate(year: y, month: 1, day: 1)
            let e = StepFormatters.utcDate(year: y, month: 12, day: 31)
            out.append(Bucketed(start: s, total: series.total(from: s, to: e)))
            y += 1
        }
        return out
    }

    private static func isTop(_ list: [Bucketed], start: Date, inYearOnly: Bool) -> (Bool, Int) {
        let targetYear = StepFormatters.utcCalendar.component(.year, from: start)
        let pool = inYearOnly
            ? list.filter { StepFormatters.utcCalendar.component(.year, from: $0.start) == targetYear }
            : list
        guard let me = pool.first(where: { $0.start == start }) else {
            return (false, pool.count)
        }
        let noneHigher = pool.allSatisfy { $0.total <= me.total }
        return (noneHigher && me.total > 0, pool.count)
    }

    private static func mostActiveWeekday(series: DaySeries, period: ReportPeriod, today: Date) -> Insight? {
        let spanEnd = period.end > today ? today : period.end
        var sums = [Int64](repeating: 0, count: 7)
        var counts = [Int](repeating: 0, count: 7)
        var loggedTotal = 0
        var d = period.start
        while d <= spanEnd {
            let v = series.stepsOn(d)
            if v > 0 {
                let dowIdx = StepFormatters.utcDayOfWeek(d).isoWeekday - 1
                sums[dowIdx] += Int64(v)
                counts[dowIdx] += 1
                loggedTotal += 1
            }
            d = StepFormatters.addDays(d, 1)
        }
        if loggedTotal < 6 { return nil }
        let ranked = (0..<7).filter { counts[$0] >= 2 }.sorted { sums[$0] > sums[$1] }
        if ranked.count < 2 { return nil }
        let best = ranked[0]
        let second = ranked[1]
        if sums[best] * 100 < sums[second] * 115 { return nil }
        let day = DayOfWeek.fromIsoWeekday(best + 1)
        return .activeWeekday(day: day)
    }

    private static func insights(
        series: DaySeries,
        period: ReportPeriod,
        today: Date,
        goal: Int,
        firstDow: DayOfWeek,
        inProgress: Bool,
        goalDays: Int,
        logged: Int,
        runs: [GoalRun]
    ) -> [Insight] {
        var out: [Insight] = []

        if let d = delta(series: series, period: period, today: today) {
            if d.percent == 0 || abs(d.percent) < 2 {
                out.append(.sameAsPrevious(previous: d.previous, paceBased: d.paceBased))
            } else {
                out.append(.vsPrevious(d))
            }
        }

        var records: [Insight] = []
        if !inProgress && period.kind != .custom {
            switch period.kind {
            case .year:
                var years = completeYears(series: series, today: today)
                let yStart = StepFormatters.utcDate(
                    year: StepFormatters.utcCalendar.component(.year, from: today),
                    month: 1,
                    day: 1
                )
                let cur = series.total(from: yStart, to: today)
                if cur > 0 {
                    years.append(Bucketed(start: yStart, total: cur))
                }
                let top = isTop(years, start: period.start, inYearOnly: false)
                if years.count >= 2 && top.0 {
                    let y = StepFormatters.utcCalendar.component(.year, from: period.start)
                    records.append(.bestYear(year: y))
                }
            case .month:
                var months = completeMonths(series: series, today: today)
                let comps = StepFormatters.utcCalendar.dateComponents([.year, .month], from: today)
                let mStart = StepFormatters.utcDate(year: comps.year ?? 1970, month: comps.month ?? 1, day: 1)
                let cur = series.total(from: mStart, to: today)
                if cur > 0 {
                    months.append(Bucketed(start: mStart, total: cur))
                }
                let ever = isTop(months, start: period.start, inYearOnly: false)
                let yr = isTop(months, start: period.start, inYearOnly: true)
                if ever.0 && ever.1 >= minRecordMonths {
                    records.append(.bestMonth(scope: .ever))
                } else if yr.0 && yr.1 >= minRecordMonths {
                    records.append(.bestMonth(scope: .year))
                }
            case .week:
                var weeks = completeWeeks(series: series, today: today, firstDow: firstDow)
                let wStart = StepFormatters.previousOrSameWeekday(today, weekday: firstDow)
                let cur = series.total(from: wStart, to: today)
                if cur > 0 {
                    weeks.append(Bucketed(start: wStart, total: cur))
                }
                let ever = isTop(weeks, start: period.start, inYearOnly: false)
                let yr = isTop(weeks, start: period.start, inYearOnly: true)
                if ever.0 && ever.1 >= minRecordWeeksEver {
                    records.append(.bestWeek(scope: .ever))
                } else if yr.0 && yr.1 >= minRecordWeeksYear {
                    records.append(.bestWeek(scope: .year))
                }
            case .custom:
                break
            }
        }

        let spanEnd = period.end > today ? today : period.end
        let filteredRuns = runs.filter { $0.isRecord && $0.end >= period.start && $0.start <= spanEnd }
        if let bestRun = filteredRuns.max(by: { $0.length < $1.length }) {
            let ongoing = bestRun.end >= StepFormatters.addDays(today, -1)
            records.append(.newLongestStreak(days: bestRun.length, ongoing: ongoing))
        }

        var top3: [(date: Date, steps: Int)] = []
        for i in series.steps.indices {
            let v = series.steps[i]
            if v <= 0 { continue }
            top3.append((StepFormatters.addDays(series.firstDay, i), v))
            top3.sort { $0.steps > $1.steps }
            if top3.count > 3 {
                top3.removeLast()
            }
        }
        if let idx = top3.firstIndex(where: { period.contains($0.date) }) {
            let e = top3[idx]
            records.append(.topDay(date: e.date, steps: e.steps, rank: idx + 1))
        }

        if goal > 0 {
            var lastGoalIdx = -1
            var found: Insight?
            for i in series.steps.indices {
                if series.steps[i] < goal { continue }
                let date = StepFormatters.addDays(series.firstDay, i)
                if period.contains(date) {
                    let gap: Int? = lastGoalIdx < 0 ? nil : (i - lastGoalIdx)
                    let historyBefore = series.logged(from: series.firstDay, to: StepFormatters.addDays(date, -1))
                    if (gap == nil && historyBefore >= 7) || (gap != nil && (gap ?? 0) >= gapDays) {
                        found = .goalAfterGap(date: date, gapDays: gap)
                    }
                }
                lastGoalIdx = i
            }
            if let f = found { records.append(f) }
        }

        if let active = mostActiveWeekday(series: series, period: period, today: today) {
            records.append(active)
        }

        func rank(_ insight: Insight) -> Int {
            switch insight {
            case .bestYear: return 0
            case .bestMonth: return 1
            case .bestWeek(let scope): return scope == .ever ? 2 : 4
            case .newLongestStreak: return 3
            case .topDay: return 5
            case .goalAfterGap: return 6
            case .activeWeekday: return 7
            default: return 9
            }
        }

        records.sort { rank($0) < rank($1) }
        for r in records {
            if out.count < maxInsights {
                out.append(r)
            }
        }
        if out.count < 2 && goal > 0 && logged > 0 {
            out.append(.goalDays(met: goalDays, logged: logged))
        }
        return out
    }

    public static func dayParts(
        period: ReportPeriod,
        today: Date,
        rowOf: (Date) -> [Int]?,
        totalOf: (Date) -> Int
    ) -> DayPartStats {
        let todayDay = StepFormatters.startOfDayUTC(today)
        var sums = [Int64](repeating: 0, count: 4)
        var included = 0
        var rows = 0
        var d = period.start
        let end = period.end > todayDay ? todayDay : period.end
        while d <= end {
            let total = totalOf(d)
            if total >= 0 {
                rows += 1
                if let r = rowOf(d), r.count >= 5, r[4] > 0, Int64(r[4]) * 100 >= Int64(total) * 80 {
                    included += 1
                    for i in 0..<4 {
                        sums[i] += Int64(r[i])
                    }
                }
            }
            d = StepFormatters.addDays(d, 1)
        }
        return DayPartStats(steps: sums, included: included, rowsInRange: rows)
    }
}
