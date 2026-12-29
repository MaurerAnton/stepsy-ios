// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/AchievementsViewModel.swift - Achievements screen state, milestone dialogs, and bell toggle.

import Foundation
import Combine

@MainActor
public final class AchievementsViewModel: ObservableObject {
    private let env: AppEnvironment

    @Published public var results: AchievementResults?
    @Published public var seenAtOpen: Set<Int> = []
    @Published public var goal: Int = 10000
    @Published public var firstDow: Int = 2
    @Published public var milestoneNotificationsEnabled: Bool = true
    @Published public var openMilestoneId: Int?
    @Published public var toastMessage: String?
    @Published public var status: LoadStatus = .loading

    public enum LoadStatus: Equatable, Sendable {
        case loading
        case ready
        case error
    }

    public init(env: AppEnvironment) {
        self.env = env
    }

    public func load(initialMilestone: Int? = nil) {
        let p = env.preferences
        self.goal = p.dailyGoalTarget
        self.firstDow = p.firstDayOfWeek
        self.milestoneNotificationsEnabled = p.milestoneNotificationsEnabled

        let cached = env.achievementsCache.load()
        let seen = env.achievementsCache.loadSeenMilestones() ?? []
        self.seenAtOpen = seen
        if let c = cached {
            self.results = c
            self.status = .ready
        }

        let fresh = AchievementsEngine.computeResults(database: env.database, goal: goal, firstDow: firstDow)
        self.results = fresh
        self.status = .ready
        if let c = cached {
            env.achievementsCache.saveSeenMilestones(seen.union(Set(c.milestones.map { $0.milestone })))
        }
        env.achievementsCache.saveSeenMilestones(seen.union(Set(fresh.milestones.map { $0.milestone })))
        if fresh.hasData {
            env.achievementsCache.save(fresh)
        } else {
            env.achievementsCache.clear()
        }
        let mSet = Set(fresh.milestones.map { $0.milestone })
        if let initial = initialMilestone, mSet.contains(initial) {
            self.openMilestoneId = initial
        }
    }

    public var milestones: [MilestoneAchievement] {
        guard let r = results else { return [] }
        return AchievementsEngine.orderedMilestones(results: r, seen: seenAtOpen)
    }

    public var isEmptyOrNoData: Bool {
        results == nil || (results?.hasData == false)
    }

    public var emptyMessage: String {
        if results == nil {
            return status == .error ? "Error loading data" : "Loading data…"
        }
        return "No data available"
    }

    public var totalSteps: Int { results?.totalSteps ?? 0 }
    public var avgStepsPerDay: Int { results?.avgStepsPerDay ?? 0 }
    public var firstDate: String? { results?.firstDate }
    public var top3Days: [DayRecord] { results?.top3Days ?? [] }

    public var recordsList: [(label: String, value: Int?, unit: String, detail: String?, note: String)] {
        guard let r = results, r.hasData else { return [] }
        var out: [(String, Int?, String, String?, String)] = []
        let weekAvailable = r.bestWeek != nil && r.firstDayOfWeek == firstDow
        let week: RangeRecord? = weekAvailable ? r.bestWeek : nil
        out.append((
            "Best week",
            week?.steps,
            StepFormatters.stepsWord(week?.steps ?? 0),
            week.map { "\(formatDate($0.startDate)) – \(formatDate($0.endDate))" },
            r.firstDayOfWeek != firstDow ? "Loading data…" : "No data available"
        ))
        out.append((
            "Most active month",
            r.bestMonth?.steps,
            r.bestMonth.map { StepFormatters.stepsWord($0.steps) } ?? "",
            r.bestMonth.map { StepFormatters.monthYearTitle($0.yearMonth) },
            "No data available"
        ))
        if goal > 0 {
            let days = r.longestStreak?.days ?? 0
            let goalKnown = r.dailyGoal == goal
            let pct = r.daysTracked > 0 ? Int((Float(r.goalReachedDays) * 100.0 / Float(r.daysTracked)).rounded()) : 0
            out.append((
                "Longest \(StepFormatters.formatSteps(goal))+ steps streak",
                goalKnown ? days : nil,
                StepFormatters.daysWordOnly(days),
                r.longestStreak.map { s in
                    if s.days > 1 {
                        return "\(formatDate(s.startDate)) – \(formatDate(s.endDate))"
                    }
                    return formatDate(s.endDate)
                },
                "Loading data…"
            ))
            out.append((
                "Goal reached",
                goalKnown ? r.goalReachedDays : nil,
                StepFormatters.daysWordOnly(r.goalReachedDays),
                goalKnown ? "\(pct)% of all days" : nil,
                "Loading data…"
            ))
        }
        return out
    }

    public var nextMilestoneInfo: (next: Int, prev: Int, remaining: Int, progress: Float)? {
        AchievementsEngine.nextMilestoneInfo(totalSteps: totalSteps)
    }

    public func toggleMilestoneNotifications() {
        let next = !milestoneNotificationsEnabled
        milestoneNotificationsEnabled = next
        env.preferences.milestoneNotificationsEnabled = next
        env.preferences.lastNotifiedMilestone = StepFormatters.milestones.last(where: { $0 < env.preferences.baseTotalSteps }) ?? 0
        toastMessage = next ? "Milestone notifications enabled" : "Milestone notifications disabled"
    }

    public func milestoneDistanceText(_ milestone: Int) -> String {
        let km = StepFormatters.distanceFor(
            steps: milestone,
            stepLengthCm: env.preferences.stepLength,
            system: env.preferences.unitSystem
        )
        return String(format: "%.0f %@", km, StepFormatters.distanceUnit(for: env.preferences.unitSystem))
    }

    public func milestoneDaysTaken(_ milestoneDate: String) -> Int? {
        ReportPresenters.daysSinceFirst(firstDate, to: milestoneDate)
    }

    private func formatDate(_ iso: String) -> String {
        guard let d = StepFormatters.parseDate(iso) else { return iso }
        return StepFormatters.formatDate(d, pattern: env.preferences.dateFormatString)
    }
}
