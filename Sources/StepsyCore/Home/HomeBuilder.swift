// SPDX-License-Identifier: GPL-3.0-only
// Home/HomeBuilder.swift - Home dashboard summaries, charts, hourly data, weekday averages, and filter visibility.

import Foundation

public final class HomeBuilder {
    private let database: StepDatabaseProtocol
    private let preferences: AppPreferences
    private let rangePrefs: UserDefaults

    public init(
        database: StepDatabaseProtocol,
        preferences: AppPreferences,
        rangePrefsSuite: String = "com.maureranton.stepsy.range_prefs"
    ) {
        self.database = database
        self.preferences = preferences
        self.rangePrefs = UserDefaults(suiteName: rangePrefsSuite) ?? .standard
    }

    // MARK: - Saved Range / Selection / Chart Preferences

    private func rangeFromKey(_ key: String?) -> Selection {
        if let k = key, let found = StepRange.allCases.first(where: { $0.rawValue == k }) {
            return .range(found)
        }
        return .range(.today)
    }

    public func loadSelection() -> Selection {
        let monthOfYear = rangePrefs.integer(forKey: "selected_month")
        if rangePrefs.bool(forKey: "is_month_selected"), rangePrefs.object(forKey: "selected_month") != nil, monthOfYear != -1 {
            let y = Int(floor(Double(monthOfYear) / 12.0))
            let m = (monthOfYear % 12) + 1
            return .month(year: y, month: m)
        }
        let year = rangePrefs.integer(forKey: "selected_year")
        if rangePrefs.bool(forKey: "is_year_selected"), rangePrefs.object(forKey: "selected_year") != nil, year != -1 {
            return .year(year)
        }
        return rangeFromKey(rangePrefs.string(forKey: "selected_range"))
    }

    public func loadSavedRange() -> Selection {
        rangeFromKey(rangePrefs.string(forKey: "selected_range"))
    }

    public func saveSelection(_ selection: Selection) {
        switch selection {
        case .range(let r):
            rangePrefs.set(r.rawValue, forKey: "selected_range")
        case .year(let y):
            rangePrefs.set(y, forKey: "selected_year")
        case .month(let y, let m):
            rangePrefs.set(y * 12 + (m - 1), forKey: "selected_month")
        }
        rangePrefs.set(selection.isMonth, forKey: "is_month_selected")
        rangePrefs.set(selection.isYear, forKey: "is_year_selected")
    }

    public func loadChartView() -> ChartView {
        if let raw = rangePrefs.string(forKey: "chart_view"), let found = ChartView(rawValue: raw) {
            return found
        }
        return rangePrefs.bool(forKey: "chart_hourly") ? .hourly : .daily
    }

    public func saveChartView(_ view: ChartView) {
        rangePrefs.set(view.rawValue, forKey: "chart_view")
    }

    public func loadChartLine() -> Bool {
        rangePrefs.bool(forKey: "chart_line")
    }

    public func saveChartLine(_ line: Bool) {
        rangePrefs.set(line, forKey: "chart_line")
    }

    public func loadFilterVisibility() -> FilterVisibility {
        guard let raw = rangePrefs.string(forKey: "visible_filters") else {
            return FilterVisibility()
        }
        let keys = Set(raw.split(separator: ",").map(String.init).filter { !$0.isEmpty })
        let ranges = Set(StepRange.allCases.filter { keys.contains($0.rawValue) })
        return FilterVisibility(years: keys.contains("YEARS"), ranges: ranges)
    }

    public func saveFilterVisibility(_ visibility: FilterVisibility) {
        var keys = visibility.ranges.map { $0.rawValue }
        if visibility.years { keys.append("YEARS") }
        rangePrefs.set(keys.joined(separator: ","), forKey: "visible_filters")
        rangePrefs.removeObject(forKey: "filter_order")
    }

    // MARK: - Unseen Milestones

    public func unseenMilestones() -> [Int64] {
        let ceiling = preferences.lastNotifiedMilestone
        if ceiling <= 0 { return [] }
        let seen = AchievementsCacheUtil().loadSeenMilestones() ?? []
        return StepFormatters.milestones.filter { $0 <= ceiling && !seen.contains(Int($0)) }
    }

    public func hasUnseenMilestones() -> Bool {
        !unseenMilestones().isEmpty
    }

    public func singleUnseenMilestone() -> Int64? {
        let list = unseenMilestones()
        return list.count == 1 ? list[0] : nil
    }

    // MARK: - Database Roll-up Helpers

    public func firstEntryDate(today: Date) -> Date {
        if let first = database.firstEntry, let parsed = StepFormatters.parseDate(first) {
            return parsed
        }
        return StepFormatters.startOfDayUTC(today)
    }

    public func stepsByDay() -> [Date: Int] {
        guard let first = database.firstEntry, let last = database.lastEntry else { return [:] }
        var map: [Date: Int] = [:]
        for entry in database.getEntries(minDate: first, maxDate: last) {
            if let d = StepFormatters.parseDate(entry.date) {
                map[d] = entry.steps
            }
        }
        return map
    }

    private func rangeDates(range: StepRange, today: Date, firstDow: DayOfWeek) -> (String, String) {
        let todayDay = StepFormatters.startOfDayUTC(today)
        func back(_ days: Int) -> (String, String) {
            let end = StepFormatters.dateString(from: todayDay)
            let start = StepFormatters.dateString(from: StepFormatters.addDays(todayDay, -days))
            return (start, end)
        }
        switch range {
        case .week:
            let start = StepFormatters.previousOrSameWeekday(todayDay, weekday: firstDow)
            let end = StepFormatters.addDays(start, 6)
            return (StepFormatters.dateString(from: start), StepFormatters.dateString(from: end))
        case .month:
            let ym = YearMonth(date: todayDay)
            return (StepFormatters.dateString(from: ym.firstDay), StepFormatters.dateString(from: ym.lastDay))
        case .seven:
            return back(6)
        case .thirty:
            return back(29)
        case .today:
            let t = StepFormatters.dateString(from: todayDay)
            return (t, t)
        case .all:
            let t = StepFormatters.dateString(from: todayDay)
            return (database.firstEntry ?? t, database.lastEntry ?? t)
        }
    }

    public func selectionDateRange(_ selection: Selection, today: Date, firstDow: DayOfWeek) -> (String, String) {
        switch selection {
        case .month(let y, let m):
            let ym = YearMonth(year: y, month: m)
            return (String(format: "%04d-%02d-01", y, m), StepFormatters.dateString(from: ym.lastDay))
        case .year(let y):
            return (String(format: "%04d-01-01", y), String(format: "%04d-12-31", y))
        case .range(let r):
            if r == .today {
                let t = StepFormatters.dateString(from: today)
                return (t, t)
            }
            return rangeDates(range: r, today: today, firstDow: firstDow)
        }
    }

    // MARK: - Home Summary

    public func loadSummary(
        selection: Selection,
        pickedDay: Date?,
        live: Int,
        today: Date,
        firstDow: DayOfWeek
    ) -> HomeSummary {
        let stepLen = preferences.stepLength
        let unit = preferences.unitSystem
        let weight = preferences.weight

        if let picked = pickedDay {
            let ds = StepFormatters.dateString(from: picked)
            let s = database.getSumSteps(ds, ds)
            let header = StepFormatters.formatDate(picked, pattern: preferences.dateFormatString)
            return HomeSummary(
                header: header,
                steps: s,
                avg: nil,
                distance: StepFormatters.distanceFor(steps: s, stepLengthCm: stepLen, system: unit),
                kcal: StepFormatters.caloriesFor(steps: s, weightKg: weight)
            )
        }

        if selection == .range(.today) {
            return HomeSummary(
                header: "Today",
                steps: live,
                avg: nil,
                distance: StepFormatters.distanceFor(steps: live, stepLengthCm: stepLen, system: unit),
                kcal: StepFormatters.caloriesFor(steps: live, weightKg: weight)
            )
        }

        let dates = selectionDateRange(selection, today: today, firstDow: firstDow)
        let header: String
        switch selection {
        case .month(let y, let m):
            header = StepFormatters.monthTitle(year: y, month: m)
        case .year(let y):
            header = "Year \(y)"
        case .range(let r):
            if r == .all, let firstDate = StepFormatters.parseDate(dates.0) {
                header = "Since \(StepFormatters.formatDate(firstDate, pattern: preferences.dateFormatString))"
            } else {
                header = r.header
            }
        }
        let total = database.getSumSteps(dates.0, dates.1)
        let gt = preferences.dailyGoalTarget
        let todayStr = StepFormatters.dateString(from: today)
        let goalDays: Int
        if gt > 0 {
            goalDays = database.getEntries(minDate: dates.0, maxDate: dates.1).filter { entry in
                let effective = entry.date == todayStr ? live : entry.steps
                return effective >= gt
            }.count
        } else {
            goalDays = 0
        }
        return HomeSummary(
            header: header,
            steps: total,
            avg: database.avgSteps(minDate: dates.0, maxDate: dates.1),
            distance: StepFormatters.distanceFor(steps: total, stepLengthCm: stepLen, system: unit),
            kcal: StepFormatters.caloriesFor(steps: total, weightKg: weight),
            goalDays: goalDays
        )
    }

    // MARK: - Daily / Weekly Chart

    public func loadChart(past7: Bool, selected: Date, live: Int, today: Date) -> HomeChartData {
        let firstDow = DayOfWeek.fromCalendarDay(preferences.firstDayOfWeek)
        let todayDay = StepFormatters.startOfDayUTC(today)
        let start: Date
        if past7 {
            start = StepFormatters.addDays(todayDay, -6)
        } else {
            start = StepFormatters.previousOrSameWeekday(selected, weekday: firstDow)
        }
        let days = (0..<7).map { StepFormatters.addDays(start, $0) }
        let dateStrings = days.map { StepFormatters.dateString(from: $0) }
        let entries = database.getEntries(minDate: dateStrings.first, maxDate: dateStrings.last)
        var byDate: [String: Int] = [:]
        for e in entries { byDate[e.date] = e.steps }
        let todayStr = StepFormatters.dateString(from: todayDay)
        let values = dateStrings.map { ds -> Int in
            if ds == todayStr { return live }
            return byDate[ds] ?? 0
        }
        let labels = days.map { StepFormatters.utcDayOfWeek($0).shortName }
        let header: String
        if past7 {
            header = "Past 7 days"
        } else {
            let weekNum = StepFormatters.utcCalendar.component(.weekOfYear, from: start)
            header = "Week \(weekNum)"
        }
        let dfPattern = preferences.dateFormatString
        let rangeStr = "\(StepFormatters.formatDate(days[0], pattern: dfPattern)) – \(StepFormatters.formatDate(days[6], pattern: dfPattern))"
        return HomeChartData(
            header: header,
            range: rangeStr,
            values: values,
            labels: labels,
            dates: days,
            past7: past7
        )
    }

    public func loadWeekdayAverages(selection: Selection, today: Date, firstDow: DayOfWeek) -> HomeChartData {
        let dates = selectionDateRange(selection, today: today, firstDow: firstDow)
        let header: String
        switch selection {
        case .month(let y, let m):
            header = StepFormatters.monthTitle(year: y, month: m)
        case .year:
            header = "Daily average"
        case .range(let r):
            if r == .all || r == .month || r == .thirty {
                header = "Daily average"
            } else {
                header = r.header
            }
        }
        let firstDowCal = preferences.firstDayOfWeek
        var sums = [Int64](repeating: 0, count: 7)
        var counts = [Int](repeating: 0, count: 7)
        var dayCount = 0
        for entry in database.getEntries(minDate: dates.0, maxDate: dates.1) {
            guard let date = StepFormatters.parseDate(entry.date) else { continue }
            let dowIso = StepFormatters.utcDayOfWeek(date).isoWeekday
            let offset = (dowIso - (firstDowCal - 1) + 7) % 7
            if offset >= 0 && offset < 7 {
                sums[offset] += Int64(entry.steps)
                counts[offset] += 1
            }
            dayCount += 1
        }
        let values = (0..<7).map { i in
            counts[i] > 0 ? Int(sums[i] / Int64(counts[i])) : 0
        }
        let labels = (0..<7).map { i in
            DayOfWeek.fromCalendarDay(((firstDowCal - 1 + i) % 7) + 1).shortName
        }
        return HomeChartData(
            header: header,
            range: StepFormatters.daysWithCount(dayCount),
            values: values,
            labels: labels,
            dates: [],
            past7: false,
            weekdayAverages: true
        )
    }

    // MARK: - Monthly Chart

    public func buildMonthlyChart(
        dayTotals: [Date: Int],
        past12: Bool,
        allTime: Bool,
        year: Int,
        today: Date
    ) -> MonthlyChartData {
        let todayDay = StepFormatters.startOfDayUTC(today)
        let currentMonth = YearMonth(date: todayDay)
        var totals = [Int64](repeating: 0, count: 12)
        var dayCounts = [Int](repeating: 0, count: 12)
        let labels: [String]
        let months: [YearMonth]
        let todayIndex: Int

        if allTime {
            for (date, steps) in dayTotals where date <= todayDay {
                let idx = YearMonth(date: date).month - 1
                totals[idx] += Int64(max(0, steps))
                dayCounts[idx] += 1
            }
            todayIndex = currentMonth.month - 1
            if dayTotals[todayDay] == nil {
                dayCounts[todayIndex] += 1
            }
            labels = StepFormatters.romanMonths
            months = (1...12).map { month in
                YearMonth(year: month <= currentMonth.month ? currentMonth.year : currentMonth.year - 1, month: month)
            }
        } else {
            let firstMonth = past12 ? currentMonth.plusMonths(-11) : YearMonth(year: year, month: 1)
            let firstOrdinal = firstMonth.ordinal
            months = (0..<12).map { firstMonth.plusMonths($0) }
            for (date, steps) in dayTotals where date <= todayDay {
                let idx = YearMonth(date: date).ordinal - firstOrdinal
                if idx >= 0 && idx < 12 {
                    totals[idx] += Int64(max(0, steps))
                    dayCounts[idx] += 1
                }
            }
            let currentIndex = currentMonth.ordinal - firstOrdinal
            todayIndex = (currentIndex >= 0 && currentIndex < 12) ? currentIndex : -1
            if todayIndex >= 0 && dayTotals[todayDay] == nil {
                dayCounts[todayIndex] += 1
            }
            labels = months.map { StepFormatters.romanMonth($0.month) }
        }

        let header: String
        if allTime {
            header = "Monthly average"
        } else if past12 {
            header = "Average of past 12 months"
        } else {
            header = "Monthly average: \(year)"
        }
        return MonthlyChartData(
            header: header,
            labels: labels,
            totals: totals,
            dayCounts: dayCounts,
            months: months,
            todayIndex: todayIndex,
            todayDbSteps: dayTotals[todayDay] ?? 0
        )
    }

    // MARK: - Hourly Data & Averages

    public func loadHourlyDay(date: Date, liveSteps: Int, now: Date = Date()) -> HourlyDay {
        let dateStr = StepFormatters.dateString(from: date)
        var slots = database.loadSlots(date: dateStr)
        let adjustments = database.loadAdjust(date: dateStr)
        let dbTotal = database.getSumSteps(dateStr, dateStr)
        let todayStr = StepFormatters.dateString(from: now)
        let nowMinute = StepFormatters.dateAndMinuteFor(millis: Int64(now.timeIntervalSince1970 * 1000.0)).minute
        let isToday = dateStr == todayStr
        var total = dbTotal
        if isToday && liveSteps > dbTotal {
            let slotIdx = max(0, min(StepsDatabase.slotCount - 1, nowMinute / StepsDatabase.slotMinutes))
            slots[slotIdx] += liveSteps - dbTotal
            total = liveSteps
        }
        let endMinute = isToday ? nowMinute : 24 * 60
        let shiftMinutes = preferences.dayStartHour * StepsDatabase.slotMinutes
        let firstHourlyDate: String? = isToday ? nil : database.firstHourlyDate()
        let rotatedAdjustments = adjustments.map { adj -> StepAdjustment in
            let minute: Int
            if adj.minute >= 24 * 60 {
                minute = 24 * 60
            } else {
                minute = ((adj.minute - shiftMinutes) % (24 * 60) + 24 * 60) % (24 * 60)
            }
            return StepAdjustment(minute: minute, delta: adj.delta)
        }.sorted { $0.minute < $1.minute }
        let shiftedEnd = isToday ? (((endMinute - shiftMinutes) % (24 * 60) + 24 * 60) % (24 * 60)) : 24 * 60
        let beforeEra = !isToday && (firstHourlyDate == nil || dateStr < (firstHourlyDate ?? ""))
        return buildHourlyDay(
            date: dateStr,
            slots: rotateSlots(slots, shiftMinutes: shiftMinutes),
            adjustments: rotatedAdjustments,
            total: total,
            dbTotal: dbTotal,
            endMinute: shiftedEnd,
            isToday: isToday,
            beforeEra: beforeEra
        )
    }

    public func applyHourlyLive(day: HourlyDay, liveSteps: Int, shiftMinutes: Int, now: Date = Date()) -> HourlyDay {
        if liveSteps <= day.dbTotal { return day }
        var slots = day.slots
        let nowMinute = StepFormatters.dateAndMinuteFor(millis: Int64(now.timeIntervalSince1970 * 1000.0)).minute
        let nowDisplay = ((nowMinute - shiftMinutes) % (24 * 60) + 24 * 60) % (24 * 60)
        let idx = max(0, min(StepsDatabase.slotCount - 1, nowDisplay / StepsDatabase.slotMinutes))
        slots[idx] += liveSteps - day.dbTotal
        return buildHourlyDay(
            date: day.date,
            slots: slots,
            adjustments: day.adjustments,
            total: liveSteps,
            dbTotal: day.dbTotal,
            endMinute: nowDisplay,
            isToday: true,
            beforeEra: day.beforeEra
        )
    }

    public func buildHourlyDay(
        date: String,
        slots: [Int],
        adjustments: [StepAdjustment],
        total: Int,
        dbTotal: Int,
        endMinute: Int,
        isToday: Bool,
        beforeEra: Bool = false
    ) -> HourlyDay {
        let sumSlots = slots.reduce(0, +)
        let sumAdjust = adjustments.reduce(0) { $0 + $1.delta }
        let untimed = max(0, total - sumSlots - sumAdjust)
        let hasData = slots.contains { $0 > 0 }
        let firstSlot = slots.firstIndex(where: { $0 > 0 }) ?? -1
        let partial = hasData && firstSlot > 0 && untimed >= 100
        let startMinute = partial ? firstSlot * StepsDatabase.slotMinutes : 0
        let clampedEnd = max(0, min(24 * 60, endMinute))
        let adjustToEnd = adjustments.filter { $0.minute <= clampedEnd }.reduce(0) { $0 + $1.delta }
        let finalValue = max(0, total - adjustToEnd)

        var points: [HourlyPoint] = []
        var prefix = 0
        var minute = startMinute
        while minute <= clampedEnd {
            points.append(HourlyPoint(minute: minute, value: max(0, untimed + prefix)))
            let slot = minute / StepsDatabase.slotMinutes
            if minute % StepsDatabase.slotMinutes == 0 && slot < slots.count {
                prefix += slots[slot]
            }
            minute += StepsDatabase.slotMinutes
        }
        if points.isEmpty || (points.last?.minute ?? 0) < clampedEnd {
            points.append(HourlyPoint(minute: clampedEnd, value: finalValue))
        } else if isToday && points.last?.value != finalValue {
            points.append(HourlyPoint(minute: clampedEnd + 1, value: finalValue))
        }
        return HourlyDay(
            date: date,
            slots: slots,
            adjustments: adjustments,
            points: points,
            untimed: untimed,
            partial: partial,
            hasData: hasData,
            startMinute: startMinute,
            endMinute: clampedEnd,
            total: total,
            dbTotal: dbTotal,
            beforeEra: beforeEra
        )
    }

    public func loadHourlyAverage(selection: Selection, today: Date, firstDow: DayOfWeek) -> HourlyAverage {
        let dates = selectionDateRange(selection, today: today, firstDow: firstDow)
        let entries = database.getEntries(minDate: dates.0, maxDate: dates.1)
        var dayTotals: [String: Int] = [:]
        for e in entries { dayTotals[e.date] = e.steps }
        let shiftMinutes = preferences.dayStartHour * StepsDatabase.slotMinutes
        let slotDays = database.loadSlotsRange(minDate: dates.0, maxDate: dates.1)
        var prefixes: [[Int64]] = []
        for day in slotDays {
            guard let total = dayTotals[day.date] else { continue }
            let sum = day.slots.reduce(0, +)
            if !day.slots.contains(where: { $0 > 0 }) || Int64(sum) * 100 < Int64(total) * 80 {
                continue
            }
            prefixes.append(prefixSums(rotateSlots(day.slots, shiftMinutes: shiftMinutes)))
        }
        let included = prefixes.count
        let points: [HourlyPoint]
        if included == 0 {
            points = []
        } else {
            points = (0...StepsDatabase.slotCount).map { i in
                let sum = prefixes.reduce(Int64(0)) { $0 + $1[i] }
                return HourlyPoint(minute: i * StepsDatabase.slotMinutes, value: Int(sum / Int64(included)))
            }
        }
        return HourlyAverage(
            points: points,
            included: included,
            days: dayTotals.count,
            excluded: max(0, dayTotals.count - included)
        )
    }

    public func rotateSlots(_ slots: [Int], shiftMinutes: Int) -> [Int] {
        let dayMinutes = 24 * 60
        if ((shiftMinutes % dayMinutes) + dayMinutes) % dayMinutes == 0 { return slots }
        let hours = ((shiftMinutes / StepsDatabase.slotMinutes) % StepsDatabase.slotCount + StepsDatabase.slotCount) % StepsDatabase.slotCount
        return (0..<StepsDatabase.slotCount).map { j in
            let idx = (j + hours) % StepsDatabase.slotCount
            return idx < slots.count ? slots[idx] : 0
        }
    }

    private func prefixSums(_ slots: [Int]) -> [Int64] {
        var prefix = [Int64](repeating: 0, count: slots.count + 1)
        for i in slots.indices {
            prefix[i + 1] = prefix[i] + Int64(slots[i])
        }
        return prefix
    }
}

private extension Selection {
    var isMonth: Bool {
        if case .month = self { return true }
        return false
    }

    var isYear: Bool {
        if case .year = self { return true }
        return false
    }
}
