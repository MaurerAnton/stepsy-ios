// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/HomeViewModel.swift - Dashboard state machine for day/range/month navigation, charts, calendar, and edits.

import Foundation
import Combine

@MainActor
public final class HomeViewModel: ObservableObject {
    private let env: AppEnvironment
    public private(set) var nowProvider: () -> Date

    @Published public var steps: Int = 0
    @Published public var paused: Bool = false
    @Published public var goal: Int = 10000
    @Published public var hourlyEnabled: Bool = true
    @Published public var dayStartHour: Int = 0
    @Published public var selection: Selection = .range(.today)
    @Published public var filters: FilterVisibility = FilterVisibility()
    @Published public var pickedDay: Date?
    @Published public var selectedDate: Date = Date()
    @Published public var chartView: ChartView = .daily
    @Published public var chartLine: Bool = false
    @Published public var version: Int = 0
    @Published public var summary: HomeSummary = HomeSummary(header: "Today", steps: 0, avg: nil, distance: 0, kcal: 0)
    @Published public var chartData: HomeChartData = HomeChartData(header: "Past 7 days", range: "", values: [], labels: [], dates: [], past7: true)
    @Published public var monthlyChart: MonthlyChartData?
    @Published public var monthlyValues: [Int] = []
    @Published public var hourlyDay: HourlyDay?
    @Published public var hourlyAverage: HourlyAverage?
    @Published public var dayTotals: [Date: Int] = [:]
    @Published public var heat: [Date: Float] = [:]
    @Published public var lapDays: [Date: Float] = [:]
    @Published public var streakDays: Set<Date> = []
    @Published public var streakCount: Int = 0
    @Published public var hasNewMilestones: Bool = false
    @Published public var singleNewMilestone: Int? = nil
    @Published public var toastMessage: ToastBanner?
    @Published public var showGoalDialog: Bool = false
    @Published public var showEditStepsDialog: Bool = false
    @Published public var showFilterPicker: Bool = false
    @Published public var showHeroHintDialog: Bool = false
    @Published public var showCalendarHintDialog: Bool = false
    @Published public var showStepHintDialog: Bool = false
    @Published public var showDailyGoalHelp: Bool = false
    @Published public var showPauseSheet: Bool = false
    @Published public var pendingDecreaseValue: Int? = nil
    @Published public var minDate: Date = Date()

    public struct ToastBanner: Equatable, Identifiable {
        public let id = UUID()
        public let message: String
        public let isSuccess: Bool

        public init(message: String, isSuccess: Bool) {
            self.message = message
            self.isSuccess = isSuccess
        }
    }

    public init(env: AppEnvironment, nowProvider: @escaping () -> Date = { Date() }) {
        self.env = env
        self.nowProvider = nowProvider
    }

    // MARK: - Derived State

    public var today: Date {
        StepFormatters.startOfDayUTC(nowProvider())
    }

    public var effectivePickedDay: Date? {
        guard let p = pickedDay else { return nil }
        return p == today ? nil : p
    }

    public var viewSelection: Selection {
        if pickedDay == today { return .range(.today) }
        return selection
    }

    public var isTodayView: Bool {
        pickedDay == today || (pickedDay == nil && selection == .range(.today))
    }

    public var isDayView: Bool {
        pickedDay != nil || selection == .range(.today)
    }

    public var isEditable: Bool {
        pickedDay != nil || selection == .range(.today)
    }

    public var hourlyMode: Bool {
        hourlyEnabled && chartView == .hourly
    }

    public var dailyAvgMode: Bool {
        pickedDay == nil &&
            selection != .range(.today) &&
            selection != .range(.seven) &&
            selection != .range(.week)
    }

    public var availableYears: [Int] {
        Array(Set(dayTotals.filter { $0.value > 0 }.keys.map { StepFormatters.utcCalendar.component(.year, from: $0) })).sorted()
    }

    public var filterOptions: [(selection: Selection, label: String)] {
        var options: [(Selection, String)] = StepRange.allCases
            .filter { filters.ranges.contains($0) }
            .map { (.range($0), $0.label) }
        if filters.years {
            options += availableYears.map { (.year($0), "\($0)") }
        }
        return options
    }

    public var goalMet: Bool {
        goal > 0 && steps >= goal
    }

    public var ringBase: Int {
        if isTodayView { return steps }
        if pickedDay != nil { return summary.steps }
        return summary.avg ?? 0
    }

    public var progress: Float {
        goal > 0 ? Float(ringBase) / Float(goal) : 0
    }

    public var heroReached: Bool {
        goal > 0 && progress >= 1.0
    }

    public var goalMultiplierText: String? {
        ReportPresenters.goalMultiplierText(base: ringBase, goal: goal)
    }

    public var showTodayButton: Bool {
        if pickedDay == today { return false }
        if pickedDay != nil { return true }
        return selection != .range(.today)
    }

    public var monthlyHighlightIndex: Int? {
        guard let chart = monthlyChart else { return nil }
        let targetMonth: YearMonth?
        if let p = pickedDay {
            targetMonth = YearMonth(date: p)
        } else if case .month(let y, let m) = selection {
            targetMonth = YearMonth(year: y, month: m)
        } else {
            targetMonth = nil
        }
        let idx = targetMonth != nil ? (chart.months.firstIndex(of: targetMonth!) ?? -1) : chart.todayIndex
        return idx >= 0 ? idx : nil
    }

    // MARK: - Lifecycle & Refresh

    public func refreshAll() {
        env.preferences.refreshDayStartRule()
        let rule = env.preferences.dayStartRule
        let nowMs = Int64(nowProvider().timeIntervalSince1970 * 1000.0)
        let logicalToday = StepFormatters.logicalToday(rule: rule, nowMs: nowMs)
        self.steps = env.preferences.date == StepFormatters.dateString(from: logicalToday)
            ? env.preferences.steps
            : env.motionEngine.state.todaySteps
        self.paused = env.preferences.isPaused
        self.goal = env.preferences.dailyGoalTarget
        self.hourlyEnabled = env.preferences.hourlyBreakdown
        self.dayStartHour = env.preferences.dayStartHour

        self.filters = env.homeBuilder.loadFilterVisibility()
        let saved = env.homeBuilder.loadSelection()
        let hidden = (saved.isRange && !filters.ranges.contains(saved.rangeValue)) ||
            (saved.isYear && !filters.years) ||
            saved.isMonth
        self.selection = hidden ? .range(.today) : saved
        self.selectedDate = logicalToday
        self.chartView = env.homeBuilder.loadChartView()
        self.chartLine = env.homeBuilder.loadChartLine()

        self.dayTotals = env.homeBuilder.stepsByDay()
        self.minDate = env.homeBuilder.firstEntryDate(today: logicalToday)
        self.recomputeDerived()
    }

    public func recomputeDerived() {
        let todayDay = today
        let firstDow = DayOfWeek.fromCalendarDay(env.preferences.firstDayOfWeek)
        let effDay = effectivePickedDay
        let viewSel = viewSelection

        let baseSummary = env.homeBuilder.loadSummary(
            selection: viewSel,
            pickedDay: effDay,
            live: steps,
            today: todayDay,
            firstDow: firstDow
        )
        if isTodayView {
            self.summary = HomeSummary(
                header: baseSummary.header,
                steps: steps,
                avg: baseSummary.avg,
                distance: baseSummary.distance,
                kcal: baseSummary.kcal,
                goalDays: baseSummary.goalDays
            )
        } else {
            self.summary = baseSummary
        }

        // Chart
        var chartBase: HomeChartData
        if dailyAvgMode {
            chartBase = env.homeBuilder.loadWeekdayAverages(selection: selection, today: todayDay, firstDow: firstDow)
        } else if pickedDay == nil && selection == .range(.week) {
            chartBase = env.homeBuilder.loadChart(past7: false, selected: todayDay, live: 0, today: todayDay)
        } else {
            chartBase = env.homeBuilder.loadChart(past7: effDay == nil, selected: selectedDate, live: 0, today: todayDay)
        }
        if let idx = chartBase.dates.firstIndex(of: todayDay), idx < chartBase.values.count {
            var vals = chartBase.values
            vals[idx] = steps
            chartBase = HomeChartData(
                header: chartBase.header,
                range: chartBase.range,
                values: vals,
                labels: chartBase.labels,
                dates: chartBase.dates,
                past7: chartBase.past7,
                weekdayAverages: chartBase.weekdayAverages
            )
        }
        self.chartData = chartBase

        // Monthly chart
        if chartView == .monthly {
            let monthlyAnchor: YearMonth
            switch selection {
            case .year(let y): monthlyAnchor = YearMonth(year: y, month: 12)
            case .month(let y, let m): monthlyAnchor = YearMonth(year: y, month: m)
            case .range: monthlyAnchor = YearMonth(date: pickedDay ?? selectedDate)
            }
            let monthlyAllTime = selection == .range(.all) && pickedDay == nil
            let monthlyPast12 = !monthlyAllTime && !selection.isYear && monthlyAnchor == YearMonth(date: todayDay)
            let monthlyYear = monthlyPast12 ? StepFormatters.utcCalendar.component(.year, from: todayDay) : monthlyAnchor.year
            let built = env.homeBuilder.buildMonthlyChart(
                dayTotals: dayTotals,
                past12: monthlyPast12,
                allTime: monthlyAllTime,
                year: monthlyYear,
                today: todayDay
            )
            self.monthlyChart = built
            self.monthlyValues = built.values(liveSteps: steps)
        } else {
            self.monthlyChart = nil
            self.monthlyValues = []
        }

        // Hourly
        if hourlyEnabled {
            if isDayView {
                let targetDay = pickedDay ?? todayDay
                let baseHourly = env.homeBuilder.loadHourlyDay(date: targetDay, liveSteps: 0, now: nowProvider())
                if hourlyMode {
                    let shift = dayStartHour * StepsDatabase.slotMinutes
                    if baseHourly.date == StepFormatters.dateString(from: todayDay) {
                        self.hourlyDay = env.homeBuilder.applyHourlyLive(day: baseHourly, liveSteps: steps, shiftMinutes: shift, now: nowProvider())
                    } else {
                        self.hourlyDay = baseHourly
                    }
                } else {
                    self.hourlyDay = baseHourly
                }
                self.hourlyAverage = nil
            } else {
                self.hourlyDay = nil
                self.hourlyAverage = env.homeBuilder.loadHourlyAverage(selection: viewSel, today: todayDay, firstDow: firstDow)
            }
        } else {
            self.hourlyDay = nil
            self.hourlyAverage = nil
        }

        // Heatmap, laps, and streaks
        let todayPct = goal > 0 ? Int(Int64(steps) * 100 / Int64(goal)) : 0
        var gHeat: [Date: Float] = [:]
        if goal > 0 {
            for (d, v) in dayTotals {
                gHeat[d] = min(1.0, Float(v) / Float(goal))
            }
            gHeat[todayDay] = Float(min(todayPct, 100)) / 100.0
        }
        self.heat = gHeat
        self.lapDays = ReportPresenters.lapDaysMap(dayTotals: dayTotals, goal: goal, today: todayDay, todaySteps: steps)
        let sDays = ReportPresenters.currentStreakDates(heat: gHeat, today: todayDay)
        self.streakDays = sDays
        self.streakCount = sDays.count

        // Milestones
        self.hasNewMilestones = env.homeBuilder.hasUnseenMilestones()
        if hasNewMilestones, let single = env.homeBuilder.singleUnseenMilestone() {
            self.singleNewMilestone = Int(single)
        } else {
            self.singleNewMilestone = nil
        }
    }

    // MARK: - Navigation Actions

    public func selectFilter(_ sel: Selection) {
        selection = sel
        pickedDay = nil
        selectedDate = today
        env.homeBuilder.saveSelection(sel)
        recomputeDerived()
    }

    public func jumpToToday() {
        selection = .range(.today)
        env.homeBuilder.saveSelection(selection)
        pickedDay = nil
        selectedDate = today
        recomputeDerived()
    }

    public func moveFilter(direction: Int) {
        let list = filterOptions
        if let idx = list.firstIndex(where: { $0.selection == selection }) {
            let next = max(0, min(list.count - 1, idx + direction))
            selectFilter(list[next].selection)
        } else if let saved = list.first(where: { $0.selection == env.homeBuilder.loadSavedRange() }) ?? list.first {
            selectFilter(saved.selection)
        }
    }

    public func enterDayMode() {
        let t = today
        let prev = StepFormatters.addDays(t, -1)
        if prev < min(minDate, t) { return }
        selectedDate = prev
        pickedDay = prev
        recomputeDerived()
    }

    public func exitDayMode() {
        selection = .range(.today)
        pickedDay = nil
        selectedDate = today
        moveFilter(direction: 1)
    }

    public func stepDay(direction: Int) {
        guard let cur = pickedDay else { return }
        let t = today
        let lower = min(minDate, t)
        if lower > t { return }
        if cur == t && direction > 0 {
            exitDayMode()
            return
        }
        let next = max(lower, min(t, StepFormatters.addDays(cur, direction)))
        if next == cur { return }
        pickedDay = next
        selectedDate = next
        recomputeDerived()
    }

    public func stepMonth(direction: Int) {
        guard case .month(let y, let m) = selection else { return }
        let t = today
        let next = YearMonth(year: y, month: m).plusMonths(direction)
        let todayMonth = YearMonth(date: t)
        if next > todayMonth || next < YearMonth(date: min(minDate, t)) { return }
        selection = .month(year: next.year, month: next.month)
        selectedDate = next.atDay(1)
        recomputeDerived()
    }

    public func moveSelection(direction: Int) {
        if pickedDay != nil {
            stepDay(direction: direction)
        } else if selection.isMonth {
            stepMonth(direction: direction)
        } else if direction < 0 && selection == .range(.today) {
            enterDayMode()
        } else {
            moveFilter(direction: direction)
        }
    }

    public func pickCalendarDay(_ date: Date) {
        selectedDate = date
        pickedDay = date
        recomputeDerived()
    }

    public func openMonthOverview(year: Int, month: Int) {
        selection = .month(year: year, month: month)
        pickedDay = nil
        selectedDate = StepFormatters.utcDate(year: year, month: month, day: 1)
        recomputeDerived()
    }

    public func handleBarClick(index: Int) {
        if chartView == .monthly {
            guard let chart = monthlyChart, index >= 0 && index < chart.months.count else { return }
            let month = chart.months[index]
            if month <= YearMonth(date: today) {
                selection = .month(year: month.year, month: month.month)
                pickedDay = nil
                selectedDate = month.atDay(1)
                recomputeDerived()
            }
        } else {
            guard index >= 0 && index < chartData.dates.count else { return }
            let d = chartData.dates[index]
            if d <= today {
                selectedDate = d
                pickedDay = d
                recomputeDerived()
            }
        }
    }

    public func setChartView(_ view: ChartView) {
        chartView = view
        env.homeBuilder.saveChartView(view)
        recomputeDerived()
    }

    public func toggleChartLine() {
        chartLine.toggle()
        env.homeBuilder.saveChartLine(chartLine)
    }

    public func applyFilterVisibility(_ newFilters: FilterVisibility) {
        filters = newFilters
        env.homeBuilder.saveFilterVisibility(newFilters)
        let hidden = (selection.isYear && !newFilters.years) ||
            (selection.isRange && !newFilters.ranges.contains(selection.rangeValue))
        if hidden {
            selection = .range(.today)
            env.homeBuilder.saveSelection(selection)
            recomputeDerived()
        }
    }

    // MARK: - Manual Step Edits

    public func requestStepEdit(newSteps: Int) {
        let current = summary.steps
        if newSteps < current {
            pendingDecreaseValue = newSteps
        } else {
            commitStepEdit(newSteps)
        }
    }

    public func confirmPendingDecrease() {
        guard let target = pendingDecreaseValue else { return }
        pendingDecreaseValue = nil
        commitStepEdit(target)
    }

    public func commitStepEdit(_ newSteps: Int) {
        let clamped = max(0, newSteps)
        if let day = effectivePickedDay {
            let ds = StepFormatters.dateString(from: day)
            env.motionEngine.applyManualStepChangeForHistoricalDay(date: ds, newSteps: clamped)
            env.reportDataStore.invalidate()
            version += 1
            recomputeDerived()
        } else {
            env.motionEngine.applyManualStepChange(newSteps: clamped)
            steps = env.motionEngine.state.todaySteps
            env.reportDataStore.invalidate()
            version += 1
            recomputeDerived()
        }
        showToast("Step count updated", success: true)
    }

    // MARK: - Pause / Resume

    public func togglePause() {
        let currentlyPaused = paused
        env.timedPauseManager.clearPauseEndTime()
        if currentlyPaused {
            env.motionEngine.resumeCounting(suppressToast: true)
            paused = false
            showToast("Step counting resumed", success: true)
        } else {
            env.motionEngine.pauseCounting(timedMinutes: nil, resumeAtMs: nil, suppressToast: true)
            paused = true
            showToast("Step counting paused", success: false)
        }
        recomputeDerived()
    }

    public func pauseForMinutes(_ minutes: Int) {
        env.motionEngine.pauseCounting(timedMinutes: minutes, resumeAtMs: nil, suppressToast: true)
        paused = true
        showPauseSheet = false
        let endMs = env.timedPauseManager.getPauseEndTime()
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        let msg = "Step counting paused until \(df.string(from: Date(timeIntervalSince1970: Double(endMs) / 1000.0)))"
        showToast(msg, success: false)
    }

    public func pauseUntil(hour: Int, minute: Int) {
        let nowMs = Int64(nowProvider().timeIntervalSince1970 * 1000.0)
        let endMs = env.timedPauseManager.scheduleUntil(hour: hour, minute: minute, nowMs: nowMs)
        let mins = env.timedPauseManager.originalPauseDurationMinutes()
        env.motionEngine.pauseCounting(timedMinutes: mins, resumeAtMs: endMs, suppressToast: true)
        paused = true
        showPauseSheet = false
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        let msg = "Step counting paused until \(df.string(from: Date(timeIntervalSince1970: Double(endMs) / 1000.0)))"
        showToast(msg, success: false)
    }

    public func pauseIndefinitely() {
        env.motionEngine.pauseCounting(timedMinutes: nil, resumeAtMs: nil, suppressToast: true)
        paused = true
        showPauseSheet = false
        showToast("Step counting paused", success: false)
    }

    // MARK: - Hints

    public func evaluateHints() {
        let hm = HintManager(preferences: env.preferences)
        if !env.preferences.hintsDisabled {
            // Hints available if not seen
            _ = hm
        }
    }

    public func dismissAllHints() {
        HintManager(preferences: env.preferences).hideAll()
    }

    public func showToast(_ message: String, success: Bool) {
        toastMessage = ToastBanner(message: message, isSuccess: success)
    }
}

private extension Selection {
    var isRange: Bool {
        if case .range = self { return true }
        return false
    }

    var isYear: Bool {
        if case .year = self { return true }
        return false
    }

    var isMonth: Bool {
        if case .month = self { return true }
        return false
    }

    var rangeValue: StepRange {
        if case .range(let r) = self { return r }
        return .today
    }
}
