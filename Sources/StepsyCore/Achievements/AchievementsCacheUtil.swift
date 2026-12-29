// SPDX-License-Identifier: GPL-3.0-only
// Achievements/AchievementsCacheUtil.swift - JSON persistence for achievement results and seen milestones.

import Foundation

public final class AchievementsCacheUtil {
    private static let prefName = "stepsy_achievements_cache"
    private static let payloadKey = "stepsy_payload"
    private static let seenKey = "stepsy_seen_milestones"
    private static let schemaVersion = 4
    private static let isoDateRegex = "^[0-9]{4}-[0-9]{2}-[0-9]{2}$"
    private static let isoMonthRegex = "^[0-9]{4}-[0-9]{2}$"

    private let defaults: UserDefaults

    public init(suiteName: String = "com.maureranton.stepsy.achievements_cache") {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    public func load() -> AchievementResults? {
        guard let data = defaults.data(forKey: Self.payloadKey) else { return nil }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            clear()
            return nil
        }
        guard let schema = obj["schema"] as? Int, schema == Self.schemaVersion else {
            clear()
            return nil
        }
        guard let parsed = parseResults(obj) else {
            clear()
            return nil
        }
        return parsed
    }

    public func save(_ results: AchievementResults) {
        let obj = encodeResults(results)
        if let data = try? JSONSerialization.data(withJSONObject: obj) {
            defaults.set(data, forKey: Self.payloadKey)
        }
    }

    public func clear() {
        defaults.removeObject(forKey: Self.payloadKey)
    }

    public func loadSeenMilestones() -> Set<Int>? {
        guard let arr = defaults.stringArray(forKey: Self.seenKey) else { return nil }
        return Set(arr.compactMap { Int($0) })
    }

    public func saveSeenMilestones(_ seen: Set<Int>) {
        defaults.set(seen.map { "\($0)" }, forKey: Self.seenKey)
    }

    private func encodeResults(_ r: AchievementResults) -> [String: Any] {
        var o: [String: Any] = [
            "schema": Self.schemaVersion,
            "dailyGoal": r.dailyGoal,
            "firstDayOfWeek": r.firstDayOfWeek,
            "avg": r.avgStepsPerDay,
            "total": r.totalSteps,
            "goalDays": r.goalReachedDays,
            "daysTracked": r.daysTracked,
            "top3": r.top3Days.map { ["date": $0.date, "steps": $0.steps] },
            "milestones": r.milestones.map { ["m": $0.milestone, "date": $0.date] },
        ]
        if let fd = r.firstDate { o["firstDate"] = fd }
        if let w = r.bestWeek {
            o["bestWeek"] = ["steps": w.steps, "start": w.startDate, "end": w.endDate]
        }
        if let m = r.bestMonth {
            o["bestMonth"] = ["ym": m.yearMonth, "steps": m.steps]
        }
        if let s = r.longestStreak {
            o["streak"] = ["days": s.days, "start": s.startDate, "end": s.endDate]
        }
        return o
    }

    private func parseResults(_ o: [String: Any]) -> AchievementResults? {
        guard let dailyGoal = o["dailyGoal"] as? Int,
              let firstDow = o["firstDayOfWeek"] as? Int,
              let avg = o["avg"] as? Int, avg >= 0,
              let total = o["total"] as? Int, total >= 0,
              let goalDays = o["goalDays"] as? Int, goalDays >= 0,
              let daysTracked = o["daysTracked"] as? Int, daysTracked >= 0 else {
            return nil
        }
        let firstDate: String?
        if let raw = o["firstDate"] as? String {
            guard isValidDate(raw) else { return nil }
            firstDate = raw
        } else if o["firstDate"] == nil || o["firstDate"] is NSNull {
            firstDate = nil
        } else {
            return nil
        }

        guard let top3Raw = o["top3"] as? [[String: Any]] else { return nil }
        var top3: [DayRecord] = []
        for item in top3Raw {
            guard let d = item["date"] as? String, isValidDate(d),
                  let s = item["steps"] as? Int, s >= 0 else { return nil }
            top3.append(DayRecord(date: d, steps: s))
        }

        var bestWeek: RangeRecord?
        if let w = o["bestWeek"] as? [String: Any] {
            guard let steps = w["steps"] as? Int, steps >= 0,
                  let s = w["start"] as? String, isValidDate(s),
                  let e = w["end"] as? String, isValidDate(e) else { return nil }
            bestWeek = RangeRecord(steps: steps, startDate: s, endDate: e)
        }

        var bestMonth: MonthRecord?
        if let m = o["bestMonth"] as? [String: Any] {
            guard let steps = m["steps"] as? Int, steps >= 0,
                  let ym = m["ym"] as? String, ym.range(of: Self.isoMonthRegex, options: .regularExpression) != nil else {
                return nil
            }
            bestMonth = MonthRecord(yearMonth: ym, steps: steps)
        }

        var longestStreak: StreakRecord?
        if let s = o["streak"] as? [String: Any] {
            guard let days = s["days"] as? Int, days >= 0,
                  let st = s["start"] as? String, isValidDate(st),
                  let en = s["end"] as? String, isValidDate(en) else { return nil }
            longestStreak = StreakRecord(days: days, startDate: st, endDate: en)
        }

        guard let msRaw = o["milestones"] as? [[String: Any]] else { return nil }
        var milestones: [MilestoneRecord] = []
        for item in msRaw {
            guard let m = item["m"] as? Int, m >= 0,
                  let d = item["date"] as? String, isValidDate(d) else { return nil }
            milestones.append(MilestoneRecord(milestone: m, date: d))
        }

        return AchievementResults(
            dailyGoal: dailyGoal,
            firstDayOfWeek: firstDow,
            firstDate: firstDate,
            avgStepsPerDay: avg,
            totalSteps: total,
            goalReachedDays: goalDays,
            daysTracked: daysTracked,
            top3Days: top3,
            bestWeek: bestWeek,
            bestMonth: bestMonth,
            longestStreak: longestStreak,
            milestones: milestones
        )
    }

    private func isValidDate(_ s: String) -> Bool {
        s.range(of: Self.isoDateRegex, options: .regularExpression) != nil
    }
}
