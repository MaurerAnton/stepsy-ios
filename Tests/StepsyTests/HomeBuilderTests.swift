// SPDX-License-Identifier: GPL-3.0-only
// HomeBuilderTests.swift - Home summaries, weekly/monthly charts, hourly rotation/averages, and streak dates.

import XCTest
@testable import StepsyCore

final class HomeBuilderTests: XCTestCase {
    private var prefs: AppPreferences!
    private var db: StepsDatabase!
    private var builder: HomeBuilder!
    private var suiteBase: String!

    override func setUpWithError() throws {
        suiteBase = "com.maureranton.stepsy.tests.home.\(UUID().uuidString)"
        prefs = AppPreferences(suiteName: suiteBase)
        prefs.clearAllForTests()
        db = try StepsDatabase.makeInMemory()
        builder = HomeBuilder(
            database: db,
            preferences: prefs,
            rangePrefsSuite: "\(suiteBase).range"
        )
    }

    override func tearDown() {
        prefs.clearAllForTests()
        UserDefaults().removePersistentDomain(forName: "\(suiteBase!).range")
        super.tearDown()
    }

    private func d(_ iso: String) -> Date { StepFormatters.parseDate(iso)! }

    func testSelectionAndFilterVisibilityPersistence() {
        builder.saveSelection(.year(2025))
        XCTAssertEqual(builder.loadSelection(), .year(2025))
        builder.saveSelection(.month(year: 2026, month: 4))
        XCTAssertEqual(builder.loadSelection(), .month(year: 2026, month: 4))
        builder.saveSelection(.range(.seven))
        XCTAssertEqual(builder.loadSelection(), .range(.seven))

        let vis = FilterVisibility(years: false, ranges: [.today, .week, .thirty])
        builder.saveFilterVisibility(vis)
        XCTAssertEqual(builder.loadFilterVisibility(), vis)
    }

    func testSummaryTodayPickedAndRange() {
        db.addEntry(date: "2026-06-08", steps: 5000)
        db.addEntry(date: "2026-06-09", steps: 15000)
        db.addEntry(date: "2026-06-10", steps: 10000)
        prefs.dailyGoalTarget = 10000
        prefs.stepLengthOverride = 75.0

        let today = d("2026-06-10")
        let todaySum = builder.loadSummary(selection: .range(.today), pickedDay: nil, live: 12000, today: today, firstDow: .monday)
        XCTAssertEqual(todaySum.steps, 12000)
        XCTAssertEqual(todaySum.kcal, 420)

        let picked = builder.loadSummary(selection: .range(.today), pickedDay: d("2026-06-09"), live: 12000, today: today, firstDow: .monday)
        XCTAssertEqual(picked.steps, 15000)
        XCTAssertEqual(picked.header, "2026-06-09")

        let week = builder.loadSummary(selection: .range(.week), pickedDay: nil, live: 12000, today: today, firstDow: .monday)
        XCTAssertEqual(week.steps, 30000)
        XCTAssertEqual(week.avg, 10000)
        XCTAssertEqual(week.goalDays, 2) // Jun 9 and live 12000 on Jun 10
    }

    func testWeekdayAverages() {
        // Monday 2026-06-08 = 6000, Monday 2026-06-15 = 10000 => avg 8000
        db.addEntry(date: "2026-06-08", steps: 6000)
        db.addEntry(date: "2026-06-15", steps: 10000)
        db.addEntry(date: "2026-06-09", steps: 4000)
        let chart = builder.loadWeekdayAverages(selection: .range(.month), today: d("2026-06-15"), firstDow: .monday)
        XCTAssertTrue(chart.weekdayAverages)
        XCTAssertEqual(chart.values[0], 8000) // Monday offset 0
        XCTAssertEqual(chart.values[1], 4000) // Tuesday offset 1
        XCTAssertEqual(chart.labels[0], "Mon")
    }

    func testMonthlyChartPast12AndAllTime() {
        db.addEntry(date: "2026-05-10", steps: 10000)
        db.addEntry(date: "2026-05-20", steps: 20000)
        db.addEntry(date: "2026-06-01", steps: 30000)
        let totals = builder.stepsByDay()
        let today = d("2026-06-15")
        let past12 = builder.buildMonthlyChart(dayTotals: totals, past12: true, allTime: false, year: 2026, today: today)
        XCTAssertEqual(past12.months.count, 12)
        XCTAssertEqual(past12.todayIndex, 11)
        let vals = past12.values(liveSteps: 30000)
        XCTAssertEqual(vals[10], 15000) // May avg
        XCTAssertEqual(vals[11], 30000) // June today

        let allTime = builder.buildMonthlyChart(dayTotals: totals, past12: false, allTime: true, year: 2026, today: today)
        XCTAssertEqual(allTime.labels, StepFormatters.romanMonths)
        XCTAssertEqual(allTime.todayIndex, 5) // June
    }

    func testHourlyDayAndRotateSlots() {
        var slots = [Int](repeating: 0, count: 24)
        slots[8] = 1000
        slots[9] = 2000
        let rotated = builder.rotateSlots(slots, shiftMinutes: 24 * 60)
        XCTAssertEqual(rotated, slots)
        let rotated2 = builder.rotateSlots(slots, shiftMinutes: 60)
        XCTAssertEqual(rotated2[7], 1000)
        XCTAssertEqual(rotated2[8], 2000)

        let now = Date(timeIntervalSince1970: 1_781_500_400) // 2026-06-15T07:00:00Z
        let day = builder.loadHourlyDay(date: d("2026-06-15"), liveSteps: 1200, now: now)
        XCTAssertEqual(day.total, 1200)
        XCTAssertEqual(day.dbTotal, 0)
        XCTAssertTrue(day.hasData)
    }

    func testHourlyAverageFiltersIncompleteDays() {
        var fullSlots = [Int](repeating: 0, count: 24)
        fullSlots[10] = 800
        fullSlots[12] = 1200
        var sparseSlots = [Int](repeating: 0, count: 24)
        sparseSlots[10] = 200

        db.addEntry(date: "2026-06-10", steps: 2000)
        db.saveSlots(date: "2026-06-10", slots: fullSlots, dirtyMask: UInt64.max)
        db.addEntry(date: "2026-06-11", steps: 2000)
        db.saveSlots(date: "2026-06-11", slots: sparseSlots, dirtyMask: UInt64.max)

        let avg = builder.loadHourlyAverage(selection: .range(.month), today: d("2026-06-15"), firstDow: .monday)
        XCTAssertEqual(avg.included, 1)
        XCTAssertEqual(avg.days, 2)
        XCTAssertEqual(avg.excluded, 1)
        XCTAssertEqual(avg.points.last?.value, 2000)
    }

    func testStreakAndLapHelpers() {
        let today = d("2026-06-15")
        let heat: [Date: Float] = [
            today: 1.0,
            d("2026-06-14"): 1.2,
            d("2026-06-13"): 0.9,
            d("2026-06-12"): 1.0,
        ]
        let streak = ReportPresenters.currentStreakDates(heat: heat, today: today)
        XCTAssertEqual(streak, [today, d("2026-06-14")])
        XCTAssertEqual(ReportPresenters.goalMultiplierText(base: 25000, goal: 10000), "2.5×")
        XCTAssertNil(ReportPresenters.goalMultiplierText(base: 15000, goal: 10000))
    }
}
