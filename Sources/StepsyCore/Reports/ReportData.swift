// SPDX-License-Identifier: GPL-3.0-only
// Reports/ReportData.swift - Cached day series, heatmap, milestones, and day parts computation.

import Foundation

public final class ReportDataStore {
    private static let minDate = "2000-01-01"
    private static let maxDays = 40_000

    private struct Snapshot {
        let stamp: Int64
        let today: String
        let series: DaySeries
    }

    private struct PartsSnapshot {
        let stamp: Int64
        let today: String
        let first: Date
        let rows: [[Int]?]
    }

    private struct HeatKey: Hashable {
        let stamp: Int64
        let today: String
        let period: ReportPeriod
        let goal: Int
    }

    private let database: StepDatabaseProtocol
    private let preferences: AppPreferences
    private let lock = NSLock()
    private var snapshot: Snapshot?
    private var parts: PartsSnapshot?
    private var heatCache: [HeatKey: [Date: Float]] = [:]
    private var heatOrder: [HeatKey] = []

    public init(database: StepDatabaseProtocol, preferences: AppPreferences) {
        self.database = database
        self.preferences = preferences
    }

    public func invalidate() {
        lock.lock()
        snapshot = nil
        parts = nil
        heatCache.removeAll()
        heatOrder.removeAll()
        lock.unlock()
    }

    private func loadSnapshot() -> Snapshot {
        let stamp = database.changeStamp
        let today = todayString()
        lock.lock()
        if let s = snapshot, s.stamp == stamp, s.today == today {
            lock.unlock()
            return s
        }
        lock.unlock()

        let rows: [(Date, Int)] = database.loadDaySteps(minDate: Self.minDate, beforeDate: today).compactMap { pair in
            guard let d = StepFormatters.parseDate(pair.0) else { return nil }
            return (d, pair.1)
        }
        let series: DaySeries
        if rows.isEmpty {
            let todayDate = StepFormatters.parseDate(today) ?? StepFormatters.startOfDayUTC(Date())
            series = DaySeries(firstDay: todayDate, steps: [])
        } else {
            let first = rows[0].0
            let last = rows[rows.count - 1].0
            let size = StepFormatters.daysBetween(first, last) + 1
            if size > Self.maxDays {
                let todayDate = StepFormatters.parseDate(today) ?? StepFormatters.startOfDayUTC(Date())
                series = DaySeries(firstDay: todayDate, steps: [])
            } else {
                var arr = [Int](repeating: -1, count: size)
                for (d, v) in rows {
                    let idx = StepFormatters.daysBetween(first, d)
                    if idx >= 0 && idx < size {
                        arr[idx] = v
                    }
                }
                series = DaySeries(firstDay: first, steps: arr)
            }
        }
        let newSnap = Snapshot(stamp: stamp, today: today, series: series)
        lock.lock()
        snapshot = newSnap
        lock.unlock()
        return newSnap
    }

    private func todayString() -> String {
        let now = StepFormatters.currentMillis()
        return StepFormatters.todayDateString(rule: preferences.dayStartRule, nowMs: now)
    }

    private func todaySteps(today: String, live: Int?) -> Int {
        if let l = live { return l }
        if let e = database.getEntries(minDate: today, maxDate: today).first {
            return e.steps
        }
        return -1
    }

    public func bounds() -> ReportBounds {
        let today = StepFormatters.parseDate(todayString()) ?? StepFormatters.startOfDayUTC(Date())
        let first = database.firstEntry.flatMap { StepFormatters.parseDate($0) }
        return ReportBounds(firstDate: first, today: today)
    }

    public func load(period: ReportPeriod, goal: Int, firstDow: DayOfWeek, liveToday: Int? = nil) -> PeriodReport {
        let snap = loadSnapshot()
        let today = StepFormatters.parseDate(snap.today) ?? StepFormatters.startOfDayUTC(Date())
        let series = snap.series.extendedWith(day: today, todaySteps: todaySteps(today: snap.today, live: liveToday))
        return ReportCompute.build(series: series, period: period, today: today, goal: goal, firstDow: firstDow)
    }

    public func loadMilestones(period: ReportPeriod, liveToday: Int? = nil) -> [MilestoneRecord] {
        let snap = loadSnapshot()
        let today = StepFormatters.parseDate(snap.today) ?? StepFormatters.startOfDayUTC(Date())
        let live: Int?
        if let explicit = liveToday {
            live = explicit
        } else if preferences.date == snap.today {
            live = preferences.steps
        } else {
            live = nil
        }
        let series = snap.series.extendedWith(day: today, todaySteps: todaySteps(today: snap.today, live: live))
        return ReportCompute.milestones(series: series, period: period)
    }

    public func loadHeat(period: ReportPeriod, goal: Int) -> [Date: Float] {
        if goal <= 0 { return [:] }
        let snap = loadSnapshot()
        let today = StepFormatters.parseDate(snap.today) ?? StepFormatters.startOfDayUTC(Date())
        let live: Int? = preferences.date == snap.today ? preferences.steps : nil
        var heat: [Date: Float] = [:]
        var d = period.start
        let end = min(period.end, today)
        while d <= end {
            let v = d == today ? (live ?? snap.series.stepsOn(d)) : snap.series.stepsOn(d)
            if v >= 0 {
                heat[d] = Float(v) / Float(goal)
            }
            d = StepFormatters.addDays(d, 1)
        }
        let key = HeatKey(stamp: snap.stamp, today: snap.today, period: period, goal: goal)
        lock.lock()
        if heatCache[key] == nil {
            heatOrder.append(key)
        }
        heatCache[key] = heat
        while heatOrder.count > 24 {
            let oldest = heatOrder.removeFirst()
            heatCache.removeValue(forKey: oldest)
        }
        lock.unlock()
        return heat
    }

    public func peekHeat(period: ReportPeriod, goal: Int) -> [Date: Float]? {
        if goal <= 0 { return [:] }
        let key = HeatKey(stamp: database.changeStamp, today: todayString(), period: period, goal: goal)
        lock.lock()
        defer { lock.unlock() }
        return heatCache[key]
    }

    public func loadDayParts(period: ReportPeriod) -> DayPartStats {
        let snap = loadSnapshot()
        let today = StepFormatters.parseDate(snap.today) ?? StepFormatters.startOfDayUTC(Date())
        let table = loadPartsTable(snap: snap)
        let todayRow = period.end >= today ? database.loadDayParts(minDate: snap.today, maxDate: snap.today).first?.parts : nil
        let todayDbTotal = period.end >= today ? (database.getEntries(minDate: snap.today, maxDate: snap.today).first?.steps ?? -1) : -1
        return ReportCompute.dayParts(
            period: period,
            today: today,
            rowOf: { d in
                if d == today { return todayRow }
                guard let t = table else { return nil }
                let i = StepFormatters.daysBetween(t.first, d)
                if i >= 0 && i < t.rows.count { return t.rows[i] }
                return nil
            },
            totalOf: { d in
                if d == today { return todayDbTotal }
                return snap.series.stepsOn(d)
            }
        )
    }

    private func loadPartsTable(snap: Snapshot) -> PartsSnapshot? {
        if snap.series.isEmpty { return nil }
        lock.lock()
        if let p = parts, p.stamp == snap.stamp, p.today == snap.today {
            lock.unlock()
            return p
        }
        lock.unlock()

        let first = snap.series.firstDay
        let last = snap.series.lastDay
        var rows = [[Int]?](repeating: nil, count: snap.series.steps.count)
        for r in database.loadDayParts(minDate: StepFormatters.dateString(from: first), maxDate: StepFormatters.dateString(from: last)) {
            guard let d = StepFormatters.parseDate(r.date) else { continue }
            let i = StepFormatters.daysBetween(first, d)
            if i >= 0 && i < rows.count {
                rows[i] = r.parts
            }
        }
        let newParts = PartsSnapshot(stamp: snap.stamp, today: snap.today, first: first, rows: rows)
        lock.lock()
        parts = newParts
        lock.unlock()
        return newParts
    }
}
