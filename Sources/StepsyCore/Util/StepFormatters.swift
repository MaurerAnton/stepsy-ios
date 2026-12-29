// SPDX-License-Identifier: GPL-3.0-only
// Util/StepFormatters.swift - Unit conversions, date/day-start helpers, milestone levels, and display strings.

import Foundation

public enum DayOfWeek: Int, Codable, CaseIterable, Hashable, Sendable {
    case sunday = 1
    case monday = 2
    case tuesday = 3
    case wednesday = 4
    case thursday = 5
    case friday = 6
    case saturday = 7

    public var shortName: String {
        switch self {
        case .sunday: return "Sun"
        case .monday: return "Mon"
        case .tuesday: return "Tue"
        case .wednesday: return "Wed"
        case .thursday: return "Thu"
        case .friday: return "Fri"
        case .saturday: return "Sat"
        }
    }

    public var fullName: String {
        switch self {
        case .sunday: return "Sunday"
        case .monday: return "Monday"
        case .tuesday: return "Tuesday"
        case .wednesday: return "Wednesday"
        case .thursday: return "Thursday"
        case .friday: return "Friday"
        case .saturday: return "Saturday"
        }
    }

    public var narrowName: String {
        switch self {
        case .sunday: return "S"
        case .monday: return "M"
        case .tuesday: return "T"
        case .wednesday: return "W"
        case .thursday: return "T"
        case .friday: return "F"
        case .saturday: return "S"
        }
    }

    /// Converts Android Calendar.MONDAY-based first day of week (e.g. 1=Sunday, 2=Monday, 7=Saturday)
    /// to a DayOfWeek instance. Mirrors `calendarDayToDayOfWeek` in AchievementsData.kt.
    public static func fromCalendarDay(_ calDay: Int) -> DayOfWeek {
        let normalized = ((calDay - 1) % 7 + 7) % 7 + 1
        return DayOfWeek(rawValue: normalized) ?? .monday
    }

    /// Converts DayOfWeek to Android Calendar.DAY_OF_WEEK numbering (1=Sunday ... 7=Saturday).
    public var calendarDay: Int { rawValue }

    /// Converts DayOfWeek to ISO-8601 weekday (1=Monday ... 7=Sunday).
    public var isoWeekday: Int {
        let v = rawValue - 1
        return v == 0 ? 7 : v
    }

    public static func fromIsoWeekday(_ iso: Int) -> DayOfWeek {
        let normalized = ((iso - 1) % 7 + 7) % 7 + 1
        return DayOfWeek(rawValue: normalized == 7 ? 1 : normalized + 1) ?? .monday
    }

    public func adding(days: Int) -> DayOfWeek {
        let zero = rawValue - 1
        let next = ((zero + days) % 7 + 7) % 7
        return DayOfWeek(rawValue: next + 1) ?? .monday
    }
}

public struct YearMonth: Codable, Equatable, Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int

    public init(year: Int, month: Int) {
        var y = year
        var m = month
        while m < 1 {
            m += 12
            y -= 1
        }
        while m > 12 {
            m -= 12
            y += 1
        }
        self.year = y
        self.month = m
    }

    public init(date: Date) {
        let comps = StepFormatters.utcCalendar.dateComponents([.year, .month], from: date)
        self.year = comps.year ?? 1970
        self.month = comps.month ?? 1
    }

    public var ordinal: Int {
        year * 12 + (month - 1)
    }

    public init(ordinal: Int) {
        let y = Int(floor(Double(ordinal) / 12.0))
        let m = ordinal - y * 12 + 1
        self.year = y
        self.month = m
    }

    public var lengthOfMonth: Int {
        StepFormatters.daysInMonth(year: year, month: month)
    }

    public var firstDay: Date {
        StepFormatters.utcDate(year: year, month: month, day: 1)
    }

    public var lastDay: Date {
        StepFormatters.utcDate(year: year, month: month, day: lengthOfMonth)
    }

    public func previous() -> YearMonth {
        YearMonth(ordinal: ordinal - 1)
    }

    public func next() -> YearMonth {
        YearMonth(ordinal: ordinal + 1)
    }

    public func plusMonths(_ count: Int) -> YearMonth {
        YearMonth(ordinal: ordinal + count)
    }

    public func atDay(_ day: Int) -> Date {
        StepFormatters.utcDate(year: year, month: month, day: max(1, min(lengthOfMonth, day)))
    }

    public var isoString: String {
        String(format: "%04d-%02d", year, month)
    }

    public static func < (lhs: YearMonth, rhs: YearMonth) -> Bool {
        lhs.ordinal < rhs.ordinal
    }
}

public enum StepFormatters {
    public static let cmPerInch: Float = 2.54
    public static let lbPerKg: Float = 2.20462
    public static let milesPerKm: Float = 0.621371
    public static let milesPerKilometer: Float = 0.621371
    public static let slotMinutes: Int = 60
    public static let slotCount: Int = 24
    public static let dayStartPresets: [Int] = [22, 23, 0, 1, 2, 3, 4]
    public static let goalPresets: [Int] = [0, 5000, 7000, 10000]
    public static let romanMonths: [String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]
    public static let milestones: [Int64] = [
        10_000, 50_000, 100_000, 500_000, 750_000,
        1_000_000, 1_500_000, 2_000_000, 3_000_000,
        4_000_000, 5_000_000, 6_000_000, 7_000_000,
        8_000_000, 9_000_000, 10_000_000, 12_500_000,
        15_000_000, 17_500_000, 20_000_000,
    ]

    public static let utcCalendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        cal.firstWeekday = 2
        return cal
    }()

    public static var localCalendar: Calendar {
        Calendar(identifier: .gregorian)
    }

    public static func startOfDayUTC(_ date: Date) -> Date {
        utcCalendar.startOfDay(for: date)
    }

    public static func addDays(_ date: Date, _ days: Int) -> Date {
        utcCalendar.date(byAdding: .day, value: days, to: startOfDayUTC(date)) ?? startOfDayUTC(date)
    }

    public static func daysBetween(_ start: Date, _ end: Date) -> Int {
        let a = startOfDayUTC(start)
        let b = startOfDayUTC(end)
        return utcCalendar.dateComponents([.day], from: a, to: b).day ?? 0
    }

    public static func daysInMonth(year: Int, month: Int) -> Int {
        guard let range = utcCalendar.range(of: .day, in: .month, for: utcDate(year: year, month: month, day: 1)) else {
            return 30
        }
        return range.count
    }

    public static func utcDate(year: Int, month: Int, day: Int) -> Date {
        var comps = DateComponents()
        comps.year = year
        comps.month = month
        comps.day = day
        comps.hour = 12
        return utcCalendar.date(from: comps).map { utcCalendar.startOfDay(for: $0) } ?? Date(timeIntervalSince1970: 0)
    }

    public static func utcDayOfWeek(_ date: Date) -> DayOfWeek {
        utcCalendar.component(.weekday, from: startOfDayUTC(date)).asDayOfWeek
    }

    public static func previousOrSameWeekday(_ date: Date, weekday: DayOfWeek) -> Date {
        let d = startOfDayUTC(date)
        let cur = utcDayOfWeek(d).rawValue - 1
        let target = weekday.rawValue - 1
        let diff = (cur - target + 7) % 7
        return addDays(d, -diff)
    }

    public static func nextOrSameWeekday(_ date: Date, weekday: DayOfWeek) -> Date {
        let d = startOfDayUTC(date)
        let cur = utcDayOfWeek(d).rawValue - 1
        let target = weekday.rawValue - 1
        let diff = (target - cur + 7) % 7
        return addDays(d, diff)
    }

    public static func previousOrSameWeekday(_ date: Date, isoWeekday: Int) -> Date {
        previousOrSameWeekday(date, weekday: DayOfWeek.fromIsoWeekday(isoWeekday))
    }

    public static func nextOrSameWeekday(_ date: Date, isoWeekday: Int) -> Date {
        nextOrSameWeekday(date, weekday: DayOfWeek.fromIsoWeekday(isoWeekday))
    }

    // MARK: - Date String Helpers

    public static func dateString(from date: Date) -> String {
        let comps = utcCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 1970, comps.month ?? 1, comps.day ?? 1)
    }

    public static func parseDate(_ str: String) -> Date? {
        let parts = str.split(separator: "-")
        guard parts.count == 3,
              let y = Int(parts[0]),
              let m = Int(parts[1]),
              let d = Int(parts[2]),
              m >= 1 && m <= 12,
              d >= 1 && d <= daysInMonth(year: y, month: m) else {
            return nil
        }
        return utcDate(year: y, month: m, day: d)
    }

    public static func isValidISODate(_ str: String) -> Bool {
        let pattern = #"^\d{4}-\d{2}-\d{2}$"#
        guard str.range(of: pattern, options: .regularExpression) != nil else { return false }
        return parseDate(str) != nil
    }

    public static func snapTimestampToDate(_ timestampMs: Int64) -> String {
        let dayMs: Int64 = 86_400_000
        let intoDay = ((timestampMs % dayMs) + dayMs) % dayMs
        let snapped = intoDay >= 12 * 3_600_000 ? timestampMs + (dayMs - intoDay) : timestampMs - intoDay
        let date = Date(timeIntervalSince1970: Double(snapped) / 1000.0)
        return dateString(from: date)
    }

    // MARK: - Day Start Rule & Logical Day Calculation

    /// Android `shiftOf(hour)` maps 12..23 to -12..-1, and 0..11 to 0..11.
    public static func shiftOf(hour: Int) -> Int {
        var h = ((hour % 24) + 24) % 24
        if h >= 12 { h -= 24 }
        return h
    }

    /// Returns logical YYYY-MM-DD label for the wall-clock instant `ms` shifted by `hour`.
    public static func labelWith(hour: Int, ms: Int64, timeZone: TimeZone = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let shiftedDate = Date(timeIntervalSince1970: Double(ms) / 1000.0)
            .addingTimeInterval(-Double(shiftOf(hour: hour)) * 3600.0)
        let comps = cal.dateComponents([.year, .month, .day], from: shiftedDate)
        return String(format: "%04d-%02d-%02d", comps.year ?? 1970, comps.month ?? 1, comps.day ?? 1)
    }

    public static func label(rule: DayStartRule, ms: Int64, timeZone: TimeZone = .current) -> String {
        let activeHour = ms >= rule.switchMs ? rule.hour : rule.prevHour
        return labelWith(hour: activeHour, ms: ms, timeZone: timeZone)
    }

    public static func nextLabelChangeMs(rule: DayStartRule, nowMs: Int64, timeZone: TimeZone = .current) -> Int64 {
        let current = label(rule: rule, ms: nowMs, timeZone: timeZone)
        var candidates = hourBoundaries(hours: [rule.prevHour, rule.hour], fromMs: nowMs, timeZone: timeZone)
        candidates.append(rule.switchMs)
        candidates.sort()
        for t in candidates where t > nowMs {
            let lbl = label(rule: rule, ms: t, timeZone: timeZone)
            if lbl != current {
                return t
            }
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let nowDate = Date(timeIntervalSince1970: Double(nowMs) / 1000.0)
        let start = cal.startOfDay(for: nowDate)
        let tomorrow = cal.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
        return Int64(tomorrow.timeIntervalSince1970 * 1000.0)
    }

    public static func earliestSwitchMs(
        prevHour: Int,
        newHour: Int,
        nowMs: Int64,
        timeZone: TimeZone = .current
    ) -> Int64? {
        if labelWith(hour: prevHour, ms: nowMs, timeZone: timeZone) ==
            labelWith(hour: newHour, ms: nowMs, timeZone: timeZone) {
            return nowMs
        }
        for t in hourBoundaries(hours: [prevHour, newHour], fromMs: nowMs, timeZone: timeZone) {
            if labelWith(hour: prevHour, ms: t, timeZone: timeZone) ==
                labelWith(hour: newHour, ms: t, timeZone: timeZone) {
                return t
            }
        }
        return nil
    }

    public static func hourBoundaries(hours: [Int], fromMs: Int64, timeZone: TimeZone = .current) -> [Int64] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let nowDate = Date(timeIntervalSince1970: Double(fromMs) / 1000.0)
        let baseComps = cal.dateComponents([.year, .month, .day], from: nowDate)
        let baseYear = baseComps.year ?? 1970
        let baseMonth = baseComps.month ?? 1
        let baseDay = baseComps.day ?? 1
        var out: [Int64] = []
        for offset in 0..<4 {
            let dayDate = Date(timeIntervalSince1970: Double(addDays(utcDate(year: baseYear, month: baseMonth, day: baseDay), offset).timeIntervalSince1970))
            let comps = utcCalendar.dateComponents([.year, .month, .day], from: dayDate)
            for hour in hours {
                var c = DateComponents()
                c.year = comps.year
                c.month = comps.month
                c.day = comps.day
                c.hour = hour
                c.minute = 0
                c.second = 0
                if let localDate = cal.date(from: c) {
                    let ms = Int64(localDate.timeIntervalSince1970 * 1000.0)
                    if ms > fromMs {
                        out.append(ms)
                    }
                }
            }
        }
        return out.sorted()
    }

    public static func todayDateString(rule: DayStartRule, nowMs: Int64 = currentMillis(), timeZone: TimeZone = .current) -> String {
        label(rule: rule, ms: nowMs, timeZone: timeZone)
    }

    public static func currentMillis() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000.0)
    }

    public static func logicalToday(rule: DayStartRule, nowMs: Int64 = currentMillis(), timeZone: TimeZone = .current) -> Date {
        parseDate(todayDateString(rule: rule, nowMs: nowMs, timeZone: timeZone)) ?? utcDate(year: 2026, month: 1, day: 1)
    }

    // MARK: - Step, Distance, Calorie & Milestone Formatting

    public static func romanMonth(_ month: Int) -> String {
        guard month >= 1 && month <= 12 else { return "\(month)" }
        return romanMonths[month - 1]
    }

    public static func formatSteps(_ steps: Int) -> String {
        if steps >= 10_000 {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            formatter.locale = Locale(identifier: "en_US")
            return formatter.string(from: NSNumber(value: steps)) ?? "\(steps)"
        }
        return "\(steps)"
    }

    public static func formatStepsLong(_ steps: Int64) -> String {
        if steps >= 10_000 {
            let formatter = NumberFormatter()
            formatter.numberStyle = .decimal
            formatter.groupingSeparator = ","
            formatter.locale = Locale(identifier: "en_US")
            return formatter.string(from: NSNumber(value: steps)) ?? "\(steps)"
        }
        return "\(steps)"
    }

    public static func formatShortSteps(_ steps: Int64) -> String {
        if steps >= 1_000_000 {
            let millions = Double(steps) / 1_000_000.0
            if millions == Double(Int(millions)) {
                return "\(Int(millions))M"
            }
            return String(format: "%.1fM", millions)
        }
        if steps >= 1_000 {
            return "\(steps / 1_000)k"
        }
        return formatStepsLong(steps)
    }

    public static func formatShortStepsDecimal(_ steps: Int64) -> String {
        if steps >= 1_000_000 {
            return String(format: "%.1fM", Double(steps) / 1_000_000.0)
        }
        if steps >= 1_000 {
            return String(format: "%.1fk", Double(steps) / 1_000.0)
        }
        return formatStepsLong(steps)
    }

    public static func formatKcal(_ kcal: Int) -> String {
        if kcal >= 10_000 {
            return "\((kcal + 500) / 1_000)k"
        }
        return formatSteps(kcal)
    }

    public static func estimatedStepLengthCm(heightCm: Int) -> Float {
        Float(heightCm) * 0.415
    }

    public static func milestoneBadge(_ milestoneSteps: Int) -> String {
        switch milestoneSteps {
        case 20_000_000...: return "♾️"
        case 17_500_000..<20_000_000: return "🛸"
        case 15_000_000..<17_500_000: return "👽"
        case 12_500_000..<15_000_000: return "👑"
        case 10_000_000..<12_500_000: return "🦄"
        case 9_000_000..<10_000_000: return "💀"
        case 8_000_000..<9_000_000: return "🐉"
        case 7_000_000..<8_000_000: return "💫"
        case 6_000_000..<7_000_000: return "🏆"
        case 5_000_000..<6_000_000: return "💎"
        case 4_000_000..<5_000_000: return "👻"
        case 3_000_000..<4_000_000: return "🚀"
        case 2_000_000..<3_000_000: return "🥇"
        case 1_500_000..<2_000_000: return "🧭"
        case 1_000_000..<1_500_000: return "🗿"
        case 750_000..<1_000_000: return "🍀"
        case 500_000..<750_000: return "🌟"
        case 100_000..<500_000: return "🔥"
        case 50_000..<100_000: return "💪"
        default: return "🎯"
        }
    }

    public static func distanceFor(steps: Int, stepLengthCm: Float, system: UnitSystem) -> Float {
        let km = (Float(steps) * stepLengthCm) / 100_000.0
        switch system {
        case .metric:
            return km
        case .imperial:
            return km * milesPerKilometer
        }
    }

    public static func caloriesFor(steps: Int, weightKg: Float) -> Int {
        Int(Float(steps) * weightKg * 0.0005)
    }

    public static func distanceUnit(for system: UnitSystem) -> String {
        system == .imperial ? "mi" : "km"
    }

    public static func stepsWord(_ count: Int) -> String {
        abs(count) == 1 ? "step" : "steps"
    }

    public static func stepsFormatted(_ count: Int) -> String {
        let formatted = formatSteps(count)
        return abs(count) == 1 ? "\(formatted) step" : "\(formatted) steps"
    }

    public static func daysWithCount(_ count: Int) -> String {
        abs(count) == 1 ? "\(count) day" : "\(count) days"
    }

    public static func daysWordOnly(_ count: Int) -> String {
        abs(count) == 1 ? "day" : "days"
    }

    public static func distanceDisplay(steps: Int, stepLengthCm: Float, system: UnitSystem) -> String {
        String(format: "%.2f %@", distanceFor(steps: steps, stepLengthCm: stepLengthCm, system: system), distanceUnit(for: system))
    }

    public static func caloriesDisplay(steps: Int, weightKg: Float) -> String {
        "\(formatKcal(caloriesFor(steps: steps, weightKg: weightKg))) kcal"
    }

    public static func dateAndMinuteFor(millis: Int64, timeZone: TimeZone = .current) -> (date: String, minute: Int) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let d = Date(timeIntervalSince1970: Double(millis) / 1000.0)
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        let dateStr = String(format: "%04d-%02d-%02d", comps.year ?? 1970, comps.month ?? 1, comps.day ?? 1)
        let minute = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        return (dateStr, minute)
    }

    public static func timeLabel(minuteOfDay: Int, use24Hour: Bool = true) -> String {
        let total = 1440
        let m = ((minuteOfDay % total) + total) % total
        let hour = m / 60
        let minute = m % 60
        if use24Hour {
            return String(format: "%02d:%02d", hour, minute)
        }
        let suffix = hour >= 12 ? "PM" : "AM"
        var h12 = hour % 12
        if h12 == 0 { h12 = 12 }
        return String(format: "%d:%02d %@", h12, minute, suffix)
    }

    public static func formatDate(_ date: Date, pattern: String) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = pattern
        return df.string(from: startOfDayUTC(date))
    }

    public static func monthTitle(year: Int, month: Int) -> String {
        let date = utcDate(year: year, month: month, day: 1)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US")
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "MMMM yyyy"
        let raw = df.string(from: date)
        return raw.prefix(1).uppercased() + raw.dropFirst()
    }

    public static func monthYearTitle(_ isoYearMonth: String) -> String {
        let parts = isoYearMonth.split(separator: "-")
        guard parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]) else { return isoYearMonth }
        return monthTitle(year: y, month: m)
    }

    // MARK: - Body Metrics Formatting & Parsing

    public static func cmToTotalInches(_ cm: Int) -> Int {
        Int((Float(cm) / cmPerInch).rounded())
    }

    public static func totalInchesToCm(_ inches: Int) -> Int {
        Int((Float(inches) * cmPerInch).rounded())
    }

    public static func inchesToFtIn(_ totalInches: Int) -> String {
        let ft = totalInches / 12
        let ins = totalInches % 12
        return "\(ft)′\(ins)″"
    }

    public static func fmtNumber2(_ value: Float) -> String {
        String(format: "%.02f", value)
    }

    public static func heightDisplay(cm: Int, imperial: Bool) -> String {
        if imperial {
            return inchesToFtIn(cmToTotalInches(cm))
        }
        return "\(cm) cm"
    }

    public static func stepLengthDisplay(cm: Float, imperial: Bool, isDefault: Bool = false) -> String {
        let prefix = isDefault ? "~" : ""
        if imperial {
            return "\(prefix)\(fmtNumber2(cm / cmPerInch)) in"
        }
        return "\(prefix)\(fmtNumber2(cm)) cm"
    }

    public static func weightDisplay(kg: Float, imperial: Bool) -> String {
        if imperial {
            return "\(Int((kg * lbPerKg).rounded())) lbs"
        }
        return "\(Int(kg.rounded())) kg"
    }

    public static func weightDialogInitial(kg: Float, imperial: Bool) -> String {
        Int((imperial ? kg * lbPerKg : kg).rounded()).description
    }

    public static func bodyWeightToKg(input: String, imperial: Bool) -> Float {
        if imperial {
            let lbs = Float(input) ?? 0
            return lbs / lbPerKg
        }
        return Float(input) ?? 0
    }
}

private extension Int {
    var asDayOfWeek: DayOfWeek {
        DayOfWeek(rawValue: self) ?? .monday
    }
}
