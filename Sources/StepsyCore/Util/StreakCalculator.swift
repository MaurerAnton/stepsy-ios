// SPDX-License-Identifier: GPL-3.0-only
// Util/StreakCalculator.swift - Goal streak computation matching StreakCalculator.kt.

import Foundation

public enum StreakCalculator {
    /// Calculates consecutive goal-attainment streak ending today (or yesterday if today not yet met).
    public static func currentGoalStreak(
        database: StepDatabaseProtocol,
        dailyGoalTarget: Int,
        today: Date
    ) -> Int {
        guard dailyGoalTarget > 0 else { return 0 }
        var streak = 0
        if database.getSumSteps(StepFormatters.dateString(from: today), StepFormatters.dateString(from: today)) >= dailyGoalTarget {
            streak += 1
        }
        var cursor = StepFormatters.addDays(today, -1)
        while streak <= 10_000 {
            let dateStr = StepFormatters.dateString(from: cursor)
            let daySteps = database.getSumSteps(dateStr, dateStr)
            if daySteps >= dailyGoalTarget {
                streak += 1
                cursor = StepFormatters.addDays(cursor, -1)
            } else {
                break
            }
        }
        return streak
    }

    /// Returns (streakCount, formatted description) when streak > 1, mirroring `calculateGoalStreak`.
    public static func calculateGoalStreak(
        database: StepDatabaseProtocol,
        dailyGoalTarget: Int,
        today: Date
    ) -> (Int, String)? {
        guard dailyGoalTarget > 0 else { return nil }
        let streak = currentGoalStreak(database: database, dailyGoalTarget: dailyGoalTarget, today: today)
        if streak <= 1 { return nil }
        let formattedGoal = StepFormatters.formatSteps(dailyGoalTarget)
        let stepsText = StepFormatters.stepsFormatted(dailyGoalTarget)
        let daysText = StepFormatters.daysWordOnly(streak)
        let line = "Goal: \(stepsText) · \(streak) \(daysText) streak"
        _ = formattedGoal
        return (streak, line)
    }
}
