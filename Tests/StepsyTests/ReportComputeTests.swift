// SPDX-License-Identifier: GPL-3.0-only
// ReportComputeTests.swift - Period reports, goal runs, deltas, insights, milestones, day parts, and caching.

import XCTest
@testable import StepsyCore

final class ReportComputeTests: XCTestCase {
    private func date(_ s: String) -> Date {
        StepFormatters.parseDate(s)!
    }

    func testPeriodNavigationAndContaining() {
        let today = date("2026-06-15") // Monday
        let week = ReportPeriod.containing(kind: .week, date: today, firstDow: .monday)
        XCTAssertEqual(StepFormatters.dateString(from: week.start), "2026-06-15")
        XCTAssertEqual(StepFormatters.dateString(from: week.end), "2026-06-21")
        XCTAssertEqual(week.days, 7)
        XCTAssertEqual(StepFormatters.dateString(from: week.previous().start), "2026-06-08")
        XCTAssertEqual(StepFormatters.dateString(from: week.next().start), "2026-06-22")

        let month = ReportPeriod.containing(kind: .month, date: today, firstDow: .monday)
        XCTAssertEqual(StepFormatters.dateString(from: month.start), "2026-06-01")
        XCTAssertEqual(StepFormatters.dateString(from: month.end), "2026-06-30")
        XCTAssertEqual(StepFormatters.dateString(from: month.previous().start), "2026-05-01")
        XCTAssertEqual(StepFormatters.dateString(from: month.next().start), "2026-07-01")

        let year = ReportPeriod.containing(kind: .year, date: today, firstDow: .monday)
        XCTAssertEqual(StepFormatters.dateString(from: year.start), "2026-01-01")
        XCTAssertEqual(StepFormatters.dateString(from: year.end), "2026-12-31")
        XCTAssertEqual(StepFormatters.dateString(from: year.previous().start), "2025-01-01")

        let custom = ReportPeriod.containing(kind: .custom, date: today, firstDow: .monday)
        XCTAssertEqual(custom.days, 7)
        XCTAssertEqual(StepFormatters.dateString(from: custom.end), "2026-06-15")
    }

    func testDaySeriesPrefixSumsAndExtension() {
        let start = date("2026-06-10")
        let series = DaySeries(firstDay: start, steps: [1000, -1, 3000, 500])
        XCTAssertEqual(series.total(from: start, to: date("2026-06-13")), 4500)
        XCTAssertEqual(series.logged(from: start, to: date("2026-06-13")), 3)
        XCTAssertEqual(series.stepsOn(date("2026-06-11")), -1)
        XCTAssertEqual(series.stepsOn(date("2026-06-20")), -1)

        let ext = series.extendedWith(day: date("2026-06-15"), todaySteps: 700)
        XCTAssertEqual(ext.steps.count, 6)
        XCTAssertEqual(ext.stepsOn(date("2026-06-14")), -1)
        XCTAssertEqual(ext.stepsOn(date("2026-06-15")), 700)
    }

    func testBucketSelection() {
        let d = date("2026-06-15")
        XCTAssertEqual(ReportCompute.bucketFor(ReportPeriod.week(start: d)), .day)
        XCTAssertEqual(ReportCompute.bucketFor(ReportPeriod.month(YearMonth(year: 2026, month: 6))), .week)
        XCTAssertEqual(ReportCompute.bucketFor(ReportPeriod.year(2026)), .month)
        XCTAssertEqual(ReportCompute.bucketFor(ReportPeriod(kind: .custom, start: d, end: StepFormatters.addDays(d, 13))), .day)
        XCTAssertEqual(ReportCompute.bucketFor(ReportPeriod(kind: .custom, start: d, end: StepFormatters.addDays(d, 60))), .week)
        XCTAssertEqual(ReportCompute.bucketFor(ReportPeriod(kind: .custom, start: d, end: StepFormatters.addDays(d, 200))), .month)
    }

    func testBuildPeriodReportTotalsAndBestDay() {
        let start = date("2026-06-08")
        let today = date("2026-06-12")
        let series = DaySeries(firstDay: start, steps: [4000, 10500, 8000, 12000, -1, 6000, 9000, 11000])
        let period = ReportPeriod.week(start: start)
        let report = ReportCompute.build(series: series, period: period, today: today, goal: 10000, firstDow: .monday)

        XCTAssertTrue(report.inProgress)
        XCTAssertEqual(report.totalSteps, 49500)
        XCTAssertEqual(report.loggedDays, 6)
        XCTAssertEqual(report.expectedDays, 5)
        XCTAssertEqual(report.avgPerDay, 8250)
        XCTAssertEqual(report.goalDays, 2)
        XCTAssertEqual(report.bestDay?.steps, 12000)
        XCTAssertEqual(report.bestDay?.date, date("2026-06-11"))
        XCTAssertEqual(report.bars.count, 7)
        XCTAssertEqual(report.barIndexOfToday, 4)
        XCTAssertFalse(report.isEmpty)
    }

    func testGoalRunsDetectsRecords() {
        let start = date("2026-06-01")
        let series = DaySeries(firstDay: start, steps: [10000, 11000, 12000, 5000, 10000, 10000, 0, 10000, 10000, 10000, 10000])
        let runs = ReportCompute.goalRuns(series: series, goal: 10000)
        XCTAssertEqual(runs.count, 3)
        XCTAssertEqual(runs[0].length, 3)
        XCTAssertTrue(runs[0].isRecord)
        XCTAssertEqual(runs[1].length, 2)
        XCTAssertFalse(runs[1].isRecord)
        XCTAssertEqual(runs[2].length, 4)
        XCTAssertTrue(runs[2].isRecord)
    }

    func testDeltaCalculation() {
        let today = date("2026-06-15")
        let firstWeek = ReportPeriod.week(start: date("2026-06-08"))
        var steps = [Int](repeating: -1, count: 14)
        for i in 0..<7 { steps[i] = 5000 }
        for i in 7..<14 { steps[i] = 7500 }
        let series = DaySeries(firstDay: date("2026-06-01"), steps: steps)
        let delta = ReportCompute.delta(series: series, period: firstWeek, today: today)
        XCTAssertNotNil(delta)
        XCTAssertEqual(delta?.percent, 50)
        XCTAssertFalse(delta?.paceBased ?? true)
    }

    func testMilestonesCrossedWithinPeriod() {
        let start = date("2026-06-01")
        var steps = [Int](repeating: 0, count: 10)
        steps[2] = 60_000
        steps[7] = 60_000
        let series = DaySeries(firstDay: start, steps: steps)
        let period = ReportPeriod(kind: .custom, start: start, end: date("2026-06-10"))
        let ms = ReportCompute.milestones(series: series, period: period)
        XCTAssertEqual(ms.map { $0.milestone }, [10_000, 50_000, 100_000])
        XCTAssertEqual(ms[0].date, "2026-06-03")
        XCTAssertEqual(ms[2].date, "2026-06-08")
    }

    func testDayPartsIgnoresDaysBelow80PercentHourlyCoverage() {
        let p = ReportPeriod(kind: .custom, start: date("2026-06-10"), end: date("2026-06-12"))
        let totals: [Date: Int] = [
            date("2026-06-10"): 1000,
            date("2026-06-11"): 1000,
            date("2026-06-12"): 1000,
        ]
        let rows: [Date: [Int]] = [
            date("2026-06-10"): [100, 200, 300, 400, 900], // 90% included
            date("2026-06-11"): [50, 50, 50, 50, 500],    // 50% excluded
            date("2026-06-12"): [0, 0, 0, 0, 0],
        ]
        let stats = ReportCompute.dayParts(
            period: p,
            today: date("2026-06-15"),
            rowOf: { rows[$0] },
            totalOf: { totals[$0] ?? -1 }
        )
        XCTAssertEqual(stats.included, 1)
        XCTAssertEqual(stats.rowsInRange, 3)
        XCTAssertEqual(stats.steps, [100, 200, 300, 400])
        XCTAssertEqual(stats.total, 1000)
        XCTAssertEqual(stats.leader, 3)
        XCTAssertEqual(stats.share(part: 3), 0.4, accuracy: 0.001)
    }

    func testInsightsMostActiveWeekday() {
        // 4 Mondays at 12000, 4 Tuesdays at 5000
        var steps: [Int] = []
        let start = date("2026-05-04") // Monday
        for week in 0..<4 {
            steps.append(12000)
            steps.append(5000)
            for _ in 0..<5 { _ = week; steps.append(3000) }
        }
        let series = DaySeries(firstDay: start, steps: steps)
        let period = ReportPeriod(kind: .custom, start: start, end: StepFormatters.addDays(start, steps.count - 1))
        let report = ReportCompute.build(series: series, period: period, today: date("2026-07-01"), goal: 10000, firstDow: .monday)
        XCTAssertTrue(report.insights.contains {
            if case .activeWeekday(let d) = $0 { return d == .monday }
            return false
        })
    }

    func testReportDataStoreCachesAndInvalidates() {
        let suite = "com.maureranton.stepsy.tests.report.\(UUID().uuidString)"
        let prefs = AppPreferences(suiteName: suite)
        prefs.clearAllForTests()
        let db = try! StepsDatabase.makeInMemory(todayProvider: { "2026-06-15" })
        db.addEntry(date: "2026-06-10", steps: 4000)
        db.addEntry(date: "2026-06-11", steps: 6000)
        let store = ReportDataStore(database: db, preferences: prefs)
        let p = ReportPeriod(kind: .custom, start: date("2026-06-10"), end: date("2026-06-15"))
        let r1 = store.load(period: p, goal: 5000, firstDow: .monday, liveToday: 1000)
        XCTAssertEqual(r1.totalSteps, 11000)

        let heat = store.loadHeat(period: p, goal: 5000)
        XCTAssertNotNil(heat[date("2026-06-10")])
        XCTAssertEqual(store.peekHeat(period: p, goal: 5000)?[date("2026-06-10")] ?? 0, 0.8, accuracy: 0.01)

        store.invalidate()
        XCTAssertNil(store.peekHeat(period: p, goal: 5000))
    }
}
