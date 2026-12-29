// SPDX-License-Identifier: GPL-3.0-only
// StepFormattersTests.swift - Comprehensive tests for units, dates, day-start rules, and milestone formatting.

import XCTest
@testable import StepsyCore

final class StepFormattersTests: XCTestCase {
    func testDayOfWeekConversions() {
        XCTAssertEqual(DayOfWeek.fromCalendarDay(1), .sunday)
        XCTAssertEqual(DayOfWeek.fromCalendarDay(2), .monday)
        XCTAssertEqual(DayOfWeek.fromCalendarDay(7), .saturday)
        XCTAssertEqual(DayOfWeek.monday.isoWeekday, 1)
        XCTAssertEqual(DayOfWeek.sunday.isoWeekday, 7)
        XCTAssertEqual(DayOfWeek.fromIsoWeekday(1), .monday)
        XCTAssertEqual(DayOfWeek.fromIsoWeekday(7), .sunday)
        XCTAssertEqual(DayOfWeek.friday.adding(days: 3), .monday)
        XCTAssertEqual(DayOfWeek.sunday.adding(days: -1), .saturday)
    }

    func testYearMonthArithmetic() {
        let jan = YearMonth(year: 2024, month: 1)
        XCTAssertEqual(jan.previous(), YearMonth(year: 2023, month: 12))
        XCTAssertEqual(jan.next(), YearMonth(year: 2024, month: 2))
        XCTAssertEqual(jan.lengthOfMonth, 31)
        XCTAssertEqual(YearMonth(year: 2024, month: 2).lengthOfMonth, 29)
        XCTAssertEqual(YearMonth(year: 2023, month: 2).lengthOfMonth, 28)
        XCTAssertEqual(jan.isoString, "2024-01")
        XCTAssertEqual(YearMonth(ordinal: jan.ordinal), jan)
        XCTAssertTrue(YearMonth(year: 2023, month: 12) < jan)
    }

    func testStepFormatting() {
        XCTAssertEqual(StepFormatters.formatSteps(0), "0")
        XCTAssertEqual(StepFormatters.formatSteps(9999), "9999")
        XCTAssertEqual(StepFormatters.formatSteps(10000), "10,000")
        XCTAssertEqual(StepFormatters.formatSteps(123456), "123,456")

        XCTAssertEqual(StepFormatters.formatShortSteps(500), "500")
        XCTAssertEqual(StepFormatters.formatShortSteps(12000), "12k")
        XCTAssertEqual(StepFormatters.formatShortSteps(1_000_000), "1M")
        XCTAssertEqual(StepFormatters.formatShortSteps(2_500_000), "2.5M")

        XCTAssertEqual(StepFormatters.formatShortStepsDecimal(500), "500")
        XCTAssertEqual(StepFormatters.formatShortStepsDecimal(1250), "1.2k")
        XCTAssertEqual(StepFormatters.formatShortStepsDecimal(1_250_000), "1.2M")

        XCTAssertEqual(StepFormatters.formatKcal(9999), "9,999")
        XCTAssertEqual(StepFormatters.formatKcal(10000), "10k")
    }

    func testDistanceAndCalories() {
        let stepLen: Float = 75.999_99
        let km = StepFormatters.distanceFor(steps: 10000, stepLengthCm: 75.0, system: .metric)
        XCTAssertEqual(km, 7.5, accuracy: 0.001)
        let miles = StepFormatters.distanceFor(steps: 10000, stepLengthCm: 75.0, system: .imperial)
        XCTAssertEqual(miles, Float(7.5 * 0.621371), accuracy: 0.001)
        XCTAssertEqual(StepFormatters.caloriesFor(steps: 10000, weightKg: 70.0), 350)
        XCTAssertEqual(StepFormatters.estimatedStepLengthCm(heightCm: 180), 74.7, accuracy: 0.01)
        XCTAssertEqual(StepFormatters.distanceUnit(for: .metric), "km")
        XCTAssertEqual(StepFormatters.distanceUnit(for: .imperial), "mi")
        _ = stepLen
    }

    func testMilestoneBadges() {
        XCTAssertEqual(StepFormatters.milestoneBadge(5000), "🎯")
        XCTAssertEqual(StepFormatters.milestoneBadge(10_000), "🎯")
        XCTAssertEqual(StepFormatters.milestoneBadge(50_000), "💪")
        XCTAssertEqual(StepFormatters.milestoneBadge(100_000), "🔥")
        XCTAssertEqual(StepFormatters.milestoneBadge(500_000), "🌟")
        XCTAssertEqual(StepFormatters.milestoneBadge(750_000), "🍀")
        XCTAssertEqual(StepFormatters.milestoneBadge(1_000_000), "🗿")
        XCTAssertEqual(StepFormatters.milestoneBadge(12_500_000), "👑")
        XCTAssertEqual(StepFormatters.milestoneBadge(20_000_000), "♾️")
    }

    func testShiftOfAndLabelWith() {
        XCTAssertEqual(StepFormatters.shiftOf(hour: 0), 0)
        XCTAssertEqual(StepFormatters.shiftOf(hour: 12), -12)
        XCTAssertEqual(StepFormatters.shiftOf(hour: 22), -2)
        XCTAssertEqual(StepFormatters.shiftOf(hour: 23), -1)

        let utc = TimeZone(secondsFromGMT: 0)!
        // 2026-03-10 01:30 UTC with day start 2 (shift -22 => minus 22h => 2026-03-09)
        let comps = DateComponents(year: 2026, month: 3, day: 10, hour: 1, minute: 30)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let d = cal.date(from: comps)!
        let ms = Int64(d.timeIntervalSince1970 * 1000.0)
        XCTAssertEqual(StepFormatters.labelWith(hour: 2, ms: ms, timeZone: utc), "2026-03-09")
        XCTAssertEqual(StepFormatters.labelWith(hour: 0, ms: ms, timeZone: utc), "2026-03-10")
    }

    func testEarliestSwitchMs() {
        let utc = TimeZone(secondsFromGMT: 0)!
        let comps = DateComponents(year: 2026, month: 6, day: 15, hour: 10, minute: 0)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let nowMs = Int64(cal.date(from: comps)!.timeIntervalSince1970 * 1000.0)
        let switchMs = StepFormatters.earliestSwitchMs(prevHour: 0, newHour: 2, nowMs: nowMs, timeZone: utc)
        XCTAssertNotNil(switchMs)
        XCTAssertGreaterThan(switchMs ?? 0, nowMs)
        // At switch instant labels should match
        if let sw = switchMs {
            XCTAssertEqual(
                StepFormatters.labelWith(hour: 0, ms: sw, timeZone: utc),
                StepFormatters.labelWith(hour: 2, ms: sw, timeZone: utc)
            )
        }
    }

    func testNextLabelChangeMs() {
        let utc = TimeZone(secondsFromGMT: 0)!
        let rule = DayStartRule(hour: 0, prevHour: 0, switchMs: 0)
        let comps = DateComponents(year: 2026, month: 6, day: 15, hour: 10, minute: 0)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let nowMs = Int64(cal.date(from: comps)!.timeIntervalSince1970 * 1000.0)
        let nextMs = StepFormatters.nextLabelChangeMs(rule: rule, nowMs: nowMs, timeZone: utc)
        XCTAssertGreaterThan(nextMs, nowMs)
    }

    func testDateParsingAndSnap() {
        XCTAssertTrue(StepFormatters.isValidISODate("2026-02-28"))
        XCTAssertFalse(StepFormatters.isValidISODate("2026-02-30"))
        XCTAssertFalse(StepFormatters.isValidISODate("2026-2-3"))
        XCTAssertNil(StepFormatters.parseDate("invalid"))

        // 2026-01-01T13:00:00Z snaps forward to 2026-01-02
        let tsAfternoon: Int64 = 1767272400000
        XCTAssertEqual(StepFormatters.snapTimestampToDate(tsAfternoon), "2026-01-02")
        // 2026-01-01T08:00:00Z snaps backward to 2026-01-01
        let tsMorning: Int64 = 1767254400000
        XCTAssertEqual(StepFormatters.snapTimestampToDate(tsMorning), "2026-01-01")
    }

    func testBodyDisplayStrings() {
        XCTAssertEqual(StepFormatters.heightDisplay(cm: 180, imperial: false), "180 cm")
        XCTAssertEqual(StepFormatters.heightDisplay(cm: 180, imperial: true), "5′11″")
        XCTAssertEqual(StepFormatters.weightDisplay(kg: 70.0, imperial: false), "70 kg")
        XCTAssertEqual(StepFormatters.weightDisplay(kg: 70.0, imperial: true), "154 lbs")
        XCTAssertEqual(StepFormatters.weightDialogInitial(kg: 70.0, imperial: false), "70")
        XCTAssertEqual(StepFormatters.weightDialogInitial(kg: 70.0, imperial: true), "154")
        XCTAssertEqual(StepFormatters.bodyWeightToKg(input: "154", imperial: true), 154.0 / 2.20462, accuracy: 0.01)
    }

    func testWeekdayBoundaries() {
        let mon = StepFormatters.utcDate(year: 2026, month: 6, day: 15) // Monday
        let prevSun = StepFormatters.previousOrSameWeekday(mon, weekday: .sunday)
        XCTAssertEqual(StepFormatters.dateString(from: prevSun), "2026-06-14")
        let nextSat = StepFormatters.nextOrSameWeekday(mon, weekday: .saturday)
        XCTAssertEqual(StepFormatters.dateString(from: nextSat), "2026-06-20")
    }
}
