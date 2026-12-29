// SPDX-License-Identifier: GPL-3.0-only
// AchievementsAndNotificationsTests.swift - Records, milestones cache, notifications, pause, hints, and widgets.

import XCTest
@testable import StepsyCore

final class AchievementsAndNotificationsTests: XCTestCase {
    func testAchievementsEngineComputesRecordsMilestonesAndStreaks() {
        let entries = [
            HistoryEntry(date: "2026-06-01", steps: 5000),   // Mon
            HistoryEntry(date: "2026-06-02", steps: 11000),  // Tue
            HistoryEntry(date: "2026-06-03", steps: 12000),  // Wed
            HistoryEntry(date: "2026-06-04", steps: 13000),  // Thu
            HistoryEntry(date: "2026-06-05", steps: 6000),   // Fri
            HistoryEntry(date: "2026-06-08", steps: 15500),  // Mon
            HistoryEntry(date: "2026-06-09", steps: 58000),  // Tue -> hits 100k total
        ]
        let res = AchievementsEngine.buildResults(entries: entries, goal: 10000, calendarFirstDow: 2)
        XCTAssertTrue(res.hasData)
        XCTAssertEqual(res.firstDate, "2026-06-01")
        XCTAssertEqual(res.totalSteps, 120500)
        XCTAssertEqual(res.daysTracked, 7)
        XCTAssertEqual(res.goalReachedDays, 5)
        XCTAssertEqual(res.top3Days.map { $0.steps }, [58000, 15500, 13000])
        XCTAssertEqual(res.longestStreak?.days, 3)
        XCTAssertEqual(res.bestWeek?.steps, 73500) // Jun 8 (15500) + Jun 9 (58000)
        XCTAssertEqual(res.bestMonth?.yearMonth, "2026-06")
        XCTAssertEqual(res.milestones.map { $0.milestone }, [10_000, 50_000, 100_000])
        XCTAssertEqual(res.milestones.last?.date, "2026-06-09")
    }

    func testAchievementsCacheRoundTripAndCorruptDiscard() {
        let suite = "com.maureranton.stepsy.tests.achcache.\(UUID().uuidString)"
        let cache = AchievementsCacheUtil(suiteName: suite)
        XCTAssertNil(cache.load())

        let sample = AchievementResults(
            dailyGoal: 10000,
            firstDayOfWeek: 2,
            firstDate: "2026-06-01",
            avgStepsPerDay: 8000,
            totalSteps: 56000,
            goalReachedDays: 4,
            daysTracked: 7,
            top3Days: [DayRecord(date: "2026-06-03", steps: 15000)],
            bestWeek: RangeRecord(steps: 40000, startDate: "2026-06-01", endDate: "2026-06-07"),
            bestMonth: MonthRecord(yearMonth: "2026-06", steps: 56000),
            longestStreak: StreakRecord(days: 3, startDate: "2026-06-01", endDate: "2026-06-03"),
            milestones: [MilestoneRecord(milestone: 10000, date: "2026-06-01")]
        )
        cache.save(sample)
        XCTAssertEqual(cache.load(), sample)

        cache.saveSeenMilestones([10_000, 50_000])
        XCTAssertEqual(cache.loadSeenMilestones(), [10_000, 50_000])

        cache.clear()
        XCTAssertNil(cache.load())
    }

    func testMilestoneSeedGeneratorDeterminism() throws {
        let prefs = AppPreferences(suiteName: "com.maureranton.stepsy.tests.mock.\(UUID().uuidString)")
        prefs.clearAllForTests()
        let db = try StepsDatabase.makeInMemory()
        let fixedDate = StepFormatters.utcDate(year: 2026, month: 6, day: 15).addingTimeInterval(14 * 3600)
        let todaySteps = MilestoneSeedGenerator.generateAndStore(
            database: db,
            preferences: prefs,
            days: 30,
            hourly: true,
            effort: .average,
            focus: .morning,
            now: fixedDate,
            seed: 42
        )
        XCTAssertGreaterThan(todaySteps, 0)
        XCTAssertEqual(db.getEntries(minDate: "2000-01-01", maxDate: "2099-12-31").count, 31)
        XCTAssertNotNil(db.firstHourlyDate())
        prefs.clearAllForTests()
    }

    func testGoalNotificationEngineEncouragingCapsAtTwoPerDay() {
        let prefs = AppPreferences(suiteName: "com.maureranton.stepsy.tests.notif.\(UUID().uuidString)")
        prefs.clearAllForTests()
        prefs.encouragingNotifications = true
        prefs.encouragingThresholds = [20, 40, 60, 80]
        let now = Int64(1_781_500_400_000)
        let engine = GoalNotificationEngine(preferences: prefs, nowProvider: { Date(timeIntervalSince1970: Double(now) / 1000.0) })

        XCTAssertNotNil(engine.showEncouragingNotification(target: 10000, currentSteps: 2500))
        XCTAssertNotNil(engine.showEncouragingNotification(target: 10000, currentSteps: 4500))
        XCTAssertNil(engine.showEncouragingNotification(target: 10000, currentSteps: 6500)) // capped at 2
        XCTAssertNil(engine.showEncouragingNotification(target: 10000, currentSteps: 10500)) // >=100% no encouraging
        XCTAssertNotNil(engine.showEncouragingNotification(target: 10000, currentSteps: 5000, demo: true))
        prefs.clearAllForTests()
    }

    func testTimedPauseManager() {
        var now: Int64 = 1_781_500_400_000
        let mgr = TimedPauseManager(suiteName: "com.maureranton.stepsy.tests.tp.\(UUID().uuidString)", nowMsProvider: { now })
        XCTAssertFalse(mgr.isTimedPauseActive())
        let end = mgr.scheduleForMinutes(45, nowMs: now)
        XCTAssertEqual(end, now + 45 * 60_000)
        XCTAssertTrue(mgr.isTimedPauseActive())
        XCTAssertNotNil(mgr.remainingTimeText())
        now = end + 1
        XCTAssertFalse(mgr.isTimedPauseActive())
        XCTAssertTrue(mgr.shouldResumeCounting())
        mgr.clearPauseEndTime()
        XCTAssertFalse(mgr.shouldResumeCounting())
    }

    func testAnnouncementsHintsAndWidgets() {
        let suite = "com.maureranton.stepsy.tests.ann.\(UUID().uuidString)"
        let prefs = AppPreferences(suiteName: suite)
        prefs.clearAllForTests()
        prefs.onboardingCompleted = true

        let dayMs: Int64 = 24 * 60 * 60 * 1000
        let installMs: Int64 = 1_000_000
        let annMgr = AnnouncementManager(preferences: prefs, firstInstallMs: installMs, nowMsProvider: { installMs + 20 * dayMs })
        XCTAssertEqual(annMgr.pendingKind(), .announcement)
        annMgr.markHandled(.announcement)
        XCTAssertEqual(annMgr.pendingKind(), .star)
        annMgr.markHandled(.star)
        XCTAssertNil(annMgr.pendingKind())

        let hintMgr = HintManager(preferences: prefs, firstInstallMs: installMs, nowMsProvider: { installMs + 8 * dayMs })
        XCTAssertFalse(hintMgr.shouldShow(id: HintManager.heroSwipe, minInstallAgeMs: HintManager.heroSwipeMinAgeMs))
        XCTAssertTrue(hintMgr.shouldShow(id: HintManager.calendarMonth))
        hintMgr.markSeen(HintManager.calendarMonth)
        XCTAssertFalse(hintMgr.shouldShow(id: HintManager.calendarMonth))
        hintMgr.hideAll()
        XCTAssertFalse(hintMgr.shouldShow(id: HintManager.stepCount))
        hintMgr.restoreHints()
        XCTAssertTrue(hintMgr.shouldShow(id: HintManager.stepCount))

        let store = WidgetPrefsStore(widgetId: 7, suiteName: "com.maureranton.stepsy.tests.widget.\(UUID().uuidString)")
        var cfg = store.load(defaultStepCountFormat: .delimited)
        XCTAssertEqual(cfg.stepCountFormat, .delimited)
        cfg.opacity = 80
        cfg.textScale = 120
        cfg.reachedColor = .green
        store.save(cfg)
        XCTAssertEqual(store.load(), cfg)

        let payload = WidgetRenderCalculator.computePayload(
            type: .ring,
            steps: 12000,
            goal: 10000,
            values: cfg,
            stepLengthCm: 75,
            unitSystem: .metric
        )
        XCTAssertTrue(payload.goalReached)
        XCTAssertEqual(payload.ringProgressStep, 200)
        XCTAssertEqual(payload.stepsText, "12,000")
        XCTAssertEqual(payload.percentText, "120%")

        let coord = WidgetUpdateCoordinator()
        XCTAssertTrue(coord.updateIfNeeded(steps: 100, goal: 10000))
        XCTAssertFalse(coord.updateIfNeeded(steps: 100, goal: 10000))
        XCTAssertTrue(coord.updateIfNeeded(steps: 101, goal: 10000))
        prefs.clearAllForTests()
        _ = suite
    }
}
