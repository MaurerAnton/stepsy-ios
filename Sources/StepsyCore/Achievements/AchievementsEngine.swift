// SPDX-License-Identifier: GPL-3.0-only
// Achievements/AchievementsEngine.swift - Achievement results computation matching AchievementsData.kt.

import Foundation

public enum AchievementsEngine {
    private struct WeekAcc {
        var steps: Int
        let first: Date
        var last: Date
    }

    public static func computeResults(
        database: StepDatabaseProtocol,
        goal: Int,
        firstDow: Int
    ) -> AchievementResults {
        guard let first = database.firstEntry, !first.isEmpty,
              let last = database.lastEntry, !last.isEmpty else {
            return AchievementResults.empty(goal: goal, firstDow: firstDow)
        }
        return buildResults(entries: database.getEntries(minDate: first, maxDate: last), goal: goal, calendarFirstDow: firstDow)
    }

    public static func buildResults(
        entries: [HistoryEntry],
        goal: Int,
        calendarFirstDow: Int
    ) -> AchievementResults {
        var days: [Date: Int] = [:]
        for e in entries {
            guard let date = StepFormatters.parseDate(e.date) else { continue }
            if let prev = days[date] {
                if e.steps > prev { days[date] = e.steps }
            } else {
                days[date] = e.steps
            }
        }
        if days.isEmpty {
            return AchievementResults.empty(goal: goal, firstDow: calendarFirstDow)
        }

        let sortedDays = days.sorted { $0.key < $1.key }
        let firstDow = DayOfWeek.fromCalendarDay(calendarFirstDow)
        let targets = StepFormatters.milestones

        var top3: [DayRecord] = []
        var weeks: [Date: WeekAcc] = [:]
        var months: [YearMonth: Int] = [:]
        var milestones: [MilestoneRecord] = []

        var total: Int64 = 0
        var goalDays = 0
        var nextMilestone = 0
        var streak = 0
        var longest = 0
        var streakStart: Date?
        var bestStart: Date?
        var bestEnd: Date?
        var prevDate: Date?

        for (date, steps) in sortedDays {
            total += Int64(steps)
            let dateStr = StepFormatters.dateString(from: date)

            top3.append(DayRecord(date: dateStr, steps: steps))
            top3.sort { $0.steps > $1.steps }
            if top3.count > 3 { top3.removeLast() }

            let weekStart = StepFormatters.previousOrSameWeekday(date, weekday: firstDow)
            if var w = weeks[weekStart] {
                w.steps += steps
                w.last = date
                weeks[weekStart] = w
            } else {
                weeks[weekStart] = WeekAcc(steps: steps, first: date, last: date)
            }

            let ym = YearMonth(date: date)
            months[ym, default: 0] += steps

            while nextMilestone < targets.count && total >= targets[nextMilestone] {
                milestones.append(MilestoneRecord(milestone: Int(targets[nextMilestone]), date: dateStr))
                nextMilestone += 1
            }

            if steps >= goal {
                goalDays += 1
                let consecutive = prevDate != nil && date == StepFormatters.addDays(prevDate!, 1)
                if streak > 0 && consecutive {
                    streak += 1
                } else {
                    streak = 1
                    streakStart = date
                }
                if streak > longest {
                    longest = streak
                    bestStart = streakStart
                    bestEnd = date
                }
            } else {
                streak = 0
                streakStart = nil
            }
            prevDate = date
        }

        let bestWeek: RangeRecord? = weeks.values.max(by: { $0.steps < $1.steps }).map {
            RangeRecord(
                steps: $0.steps,
                startDate: StepFormatters.dateString(from: $0.first),
                endDate: StepFormatters.dateString(from: $0.last)
            )
        }
        let bestMonth: MonthRecord? = months.max(by: { $0.value < $1.value }).map {
            MonthRecord(yearMonth: $0.key.isoString, steps: $0.value)
        }
        let streakRecord: StreakRecord?
        if longest > 0, let s = bestStart, let e = bestEnd {
            streakRecord = StreakRecord(
                days: longest,
                startDate: StepFormatters.dateString(from: s),
                endDate: StepFormatters.dateString(from: e)
            )
        } else {
            streakRecord = nil
        }

        return AchievementResults(
            dailyGoal: goal,
            firstDayOfWeek: calendarFirstDow,
            firstDate: StepFormatters.dateString(from: sortedDays[0].key),
            avgStepsPerDay: Int(total / Int64(sortedDays.count)),
            totalSteps: Int(min(total, Int64(Int.max))),
            goalReachedDays: goalDays,
            daysTracked: sortedDays.count,
            top3Days: top3,
            bestWeek: bestWeek,
            bestMonth: bestMonth,
            longestStreak: streakRecord,
            milestones: milestones
        )
    }

    public static func orderedMilestones(
        results: AchievementResults,
        seen: Set<Int>
    ) -> [MilestoneAchievement] {
        results.milestones
            .sorted { $0.milestone > $1.milestone }
            .map { MilestoneAchievement(milestone: $0.milestone, date: $0.date, isNew: !seen.contains($0.milestone)) }
    }

    public static func nextMilestoneInfo(totalSteps: Int) -> (next: Int, prev: Int, remaining: Int, progress: Float)? {
        guard let next = StepFormatters.milestones.first(where: { $0 > Int64(totalSteps) }) else {
            return nil
        }
        let prev = StepFormatters.milestones.last(where: { $0 <= Int64(totalSteps) }) ?? 0
        let left = Int(next) - totalSteps
        let span = max(1, Int(next - prev))
        let progress = Float(totalSteps - Int(prev)) / Float(span)
        return (Int(next), Int(prev), max(0, left), max(0, min(1, progress)))
    }
}
