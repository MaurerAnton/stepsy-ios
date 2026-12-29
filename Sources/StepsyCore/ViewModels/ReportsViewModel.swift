// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/ReportsViewModel.swift - Reports screen period navigation, metrics, heat, milestones, and day parts.

import Foundation
import Combine

@MainActor
public final class ReportsViewModel: ObservableObject {
    public static let maxCustomRangeDays = 366

    public let env: AppEnvironment
    private let nowProvider: () -> Date
    private var hasLoaded = false

    @Published public var kind: ReportKind = .custom
    @Published public var startDate: Date = Date()
    @Published public var endDate: Date = Date()
    @Published public var goal: Int = 10000
    @Published public var firstDow: DayOfWeek = .monday
    @Published public var dateFormat: String = "yyyy-MM-dd"
    @Published public var bounds: ReportBounds?
    @Published public var report: PeriodReport?
    @Published public var milestones: [MilestoneRecord] = []
    @Published public var dayParts: DayPartStats?
    @Published public var heat: [Date: Float] = [:]
    @Published public var selectedWeekBarIndex: Int? = nil
    @Published public var showCustomRangeDialog: Bool = false
    @Published public var pickerAnchor: Date?
    @Published public var pickerRange: (start: Date, end: Date)?

    public init(env: AppEnvironment, bootKind: ReportKind? = nil, nowProvider: @escaping () -> Date = { Date() }) {
        self.env = env
        self.nowProvider = nowProvider
        if let k = bootKind {
            self.kind = k
        }
    }

    public var period: ReportPeriod {
        ReportPeriod(kind: kind, start: startDate, end: endDate)
    }

    public var hasHistory: Bool {
        bounds?.firstDate != nil
    }

    public var isSingleDay: Bool {
        kind == .custom && period.days == 1
    }

    public var visibleInsights: [Insight] {
        guard let r = report else { return [] }
        if isSingleDay {
            return r.insights.filter {
                if case .goalDays = $0 { return false }
                return true
            }
        }
        return r.insights
    }

    public var insightsText: [String] {
        visibleInsights.map { ReportPresenters.insightText($0, dateFormat: dateFormat) }
    }

    public var navigationLabel: String {
        ReportPresenters.reportNavigationLabel(period: period, dateFormat: dateFormat)
    }

    public var canShiftPrevious: Bool {
        guard let first = bounds?.firstDate else { return false }
        return period.start > first
    }

    public var canShiftNext: Bool {
        period.contains(today)
    }

    public var dayPartsHeadline: String? {
        guard let parts = dayParts, parts.included >= 3, parts.included * 2 >= parts.rowsInRange else {
            return nil
        }
        return ReportPresenters.rhythmHeadline(stats: parts)
    }

    public var dayPartsDetail: String? {
        guard let parts = dayParts, parts.included >= 3, parts.included * 2 >= parts.rowsInRange else {
            return nil
        }
        return ReportPresenters.rhythmCoverage(stats: parts)
    }

    public var shouldShowDayParts: Bool {
        if isSingleDay { return false }
        let hidden = !env.preferences.hourlyBreakdown && (dayParts?.included ?? 0) == 0
        return !hidden
    }

    public var today: Date {
        StepFormatters.startOfDayUTC(nowProvider())
    }

    public func load() {
        env.preferences.refreshDayStartRule()
        self.goal = env.preferences.dailyGoalTarget
        self.firstDow = DayOfWeek.fromCalendarDay(env.preferences.firstDayOfWeek)
        self.dateFormat = env.preferences.dateFormatString
        let b = env.reportDataStore.bounds()
        self.bounds = b
        let today = today
        if !hasLoaded {
            hasLoaded = true
            let p = ReportPeriod.containing(kind: kind, date: today, firstDow: firstDow)
            self.startDate = p.start
            self.endDate = p.end
        }
        reloadContent()
    }

    public func reloadContent() {
        let p = period
        let todayStr = StepFormatters.dateString(from: today)
        let live: Int? = env.preferences.date == todayStr ? env.preferences.steps : nil
        self.report = env.reportDataStore.load(period: p, goal: goal, firstDow: firstDow, liveToday: live)
        self.milestones = env.reportDataStore.loadMilestones(period: p, liveToday: live)
        self.dayParts = env.reportDataStore.loadDayParts(period: p)
        if kind == .month {
            self.heat = env.reportDataStore.loadHeat(period: p, goal: goal)
        } else {
            self.heat = [:]
        }
    }

    public func switchKind(_ newKind: ReportKind) {
        if newKind == .custom {
            showCustomRangeDialog = true
            return
        }
        let p = ReportPeriod.containing(kind: newKind, date: today, firstDow: firstDow)
        kind = newKind
        startDate = p.start
        endDate = p.end
        selectedWeekBarIndex = nil
        reloadContent()
    }

    public func shiftPeriod(direction: Int) {
        let current = period
        let next = direction < 0 ? current.previous() : current.next()
        kind = next.kind
        startDate = next.start
        endDate = next.end
        selectedWeekBarIndex = nil
        reloadContent()
    }

    public func applyCustomRange(start: Date, end: Date) {
        let s = StepFormatters.startOfDayUTC(start)
        let e = StepFormatters.startOfDayUTC(end)
        let low = min(s, e)
        let high = max(s, e)
        kind = .custom
        startDate = low
        endDate = high
        showCustomRangeDialog = false
        selectedWeekBarIndex = nil
        reloadContent()
    }

    // MARK: - Custom Range Picker Helpers

    public var pickerSpanDays: Int {
        if let r = pickerRange {
            return StepFormatters.daysBetween(r.start, r.end) + 1
        }
        if pickerAnchor != nil {
            return 1
        }
        return 0
    }

    public var isPickerValid: Bool {
        pickerSpanDays >= 1 && pickerSpanDays <= Self.maxCustomRangeDays
    }

    public func openCustomRangePicker() {
        pickerAnchor = nil
        pickerRange = nil
        showCustomRangeDialog = true
    }

    public func pickerSelectDate(_ date: Date) {
        let d = StepFormatters.startOfDayUTC(date)
        if pickerRange != nil {
            pickerAnchor = d
            pickerRange = nil
        } else if let a = pickerAnchor {
            if a == d { return }
            pickerAnchor = min(a, d)
            pickerRange = (min(a, d), max(a, d))
        } else {
            pickerAnchor = d
        }
    }

    public func pickerApplyPreset(days: Int) {
        if pickerSpanDays == days {
            pickerAnchor = nil
            pickerRange = nil
        } else {
            let start = StepFormatters.addDays(today, -(days - 1))
            pickerAnchor = start
            pickerRange = (start, today)
        }
    }

    public func confirmPicker() {
        if let r = pickerRange {
            applyCustomRange(start: r.start, end: r.end)
        } else if let a = pickerAnchor {
            applyCustomRange(start: a, end: a)
        }
    }

    public func barLabel(for bar: ReportBar) -> String {
        guard let r = report else { return "" }
        switch r.period.kind {
        case .week:
            let dow = StepFormatters.utcDayOfWeek(bar.start)
            return dow.shortName
        case .month:
            return ReportPresenters.weekLabel(start: bar.start, end: bar.end)
        case .year:
            let m = StepFormatters.utcCalendar.component(.month, from: bar.start)
            return StepFormatters.romanMonth(m)
        case .custom:
            switch r.bucket {
            case .month:
                let m = StepFormatters.utcCalendar.component(.month, from: bar.start)
                return StepFormatters.romanMonth(m)
            case .week:
                return ReportPresenters.weekLabel(start: bar.start, end: bar.end)
            case .day:
                let comps = StepFormatters.utcCalendar.dateComponents([.day, .month], from: bar.start)
                let day = comps.day ?? 1
                if day == 1 {
                    return "\(day) \(StepFormatters.monthTitle(year: comps.year ?? 2026, month: comps.month ?? 1).prefix(3))"
                }
                return "\(day)"
            }
        }
    }

    public func sectionTitle(for bucket: ReportBucket?, kind: ReportKind) -> String {
        switch kind {
        case .week: return "Daily steps"
        case .month: return "Average by week"
        case .year: return "Average by month"
        case .custom:
            switch bucket ?? .day {
            case .day: return "Daily steps"
            case .week: return "Average by week"
            case .month: return "Average by month"
            }
        }
    }
}
