// SPDX-License-Identifier: GPL-3.0-only
// MotionEngineTests.swift - Step counting, pause/resume, timed pause, hour slots, and manual edits.

import XCTest
@testable import StepsyCore

final class MotionEngineTests: XCTestCase {
    private var prefs: AppPreferences!
    private var db: StepsDatabase!
    private var notif: GoalNotificationEngine!
    private var timedPause: TimedPauseManager!
    private var engine: MotionEngine!
    private var fakeNowMs: Int64 = 1_781_506_800_000 // 2026-06-15T07:00:00Z
    private var inVehicle = false

    override func setUpWithError() throws {
        let suite = "com.maureranton.stepsy.tests.motion.\(UUID().uuidString)"
        prefs = AppPreferences(suiteName: suite)
        prefs.clearAllForTests()
        prefs.onboardingCompleted = true
        let utc = TimeZone(secondsFromGMT: 0)!
        db = try StepsDatabase.makeInMemory(todayProvider: { [weak self] in
            StepFormatters.todayDateString(
                rule: self?.prefs.dayStartRule ?? DayStartRule(),
                nowMs: self?.fakeNowMs ?? 0,
                timeZone: utc
            )
        })
        notif = GoalNotificationEngine(preferences: prefs, nowProvider: { [weak self] in
            Date(timeIntervalSince1970: Double(self?.fakeNowMs ?? 0) / 1000.0)
        })
        timedPause = TimedPauseManager(
            suiteName: "com.maureranton.stepsy.tests.pause.\(UUID().uuidString)",
            nowMsProvider: { [weak self] in self?.fakeNowMs ?? 0 }
        )
        engine = MotionEngine(
            database: db,
            preferences: prefs,
            notificationEngine: notif,
            timedPauseManager: timedPause,
            nowProvider: { [weak self] in self?.fakeNowMs ?? 0 },
            isInVehicleProvider: { [weak self] in self?.inVehicle ?? false }
        )
        engine.bootstrap()
        // Prime cumulative counter baseline at 0 so subsequent readings add exact deltas.
        engine.handleCounterReading(0)
    }

    override func tearDown() {
        prefs.clearAllForTests()
        prefs = nil
        db = nil
        notif = nil
        timedPause = nil
        engine = nil
        super.tearDown()
    }

    func testInitialBaselineAndCumulativeDeltas() {
        engine.handleCounterReading(100)
        XCTAssertEqual(engine.state.todaySteps, 100)
        engine.handleCounterReading(250)
        XCTAssertEqual(engine.state.todaySteps, 250)
        engine.handleCounterReading(250)
        XCTAssertEqual(engine.state.todaySteps, 250)

        // Counter reset (device reboot / sensor reset)
        engine.handleCounterReading(10)
        XCTAssertEqual(engine.state.todaySteps, 250)
        engine.handleCounterReading(60)
        XCTAssertEqual(engine.state.todaySteps, 300)
    }

    func testVehicleFilterSuppressesSteps() {
        prefs.vehicleFilterEnabled = true
        engine.refreshCachedSettings()
        engine.handleCounterReading(50)
        XCTAssertEqual(engine.state.todaySteps, 50)

        inVehicle = true
        engine.handleCounterReading(120)
        XCTAssertEqual(engine.state.todaySteps, 50)

        inVehicle = false
        engine.handleCounterReading(150)
        XCTAssertEqual(engine.state.todaySteps, 80)
    }

    func testPauseAndResumeCounting() {
        engine.handleCounterReading(100)
        XCTAssertEqual(engine.state.todaySteps, 100)

        engine.pauseCounting()
        XCTAssertTrue(engine.state.isPaused)
        XCTAssertTrue(prefs.isPaused)
        engine.handleCounterReading(300)
        XCTAssertEqual(engine.state.todaySteps, 100)

        engine.resumeCounting()
        XCTAssertFalse(engine.state.isPaused)
        XCTAssertFalse(prefs.isPaused)
        engine.handleCounterReading(350)
        XCTAssertEqual(engine.state.todaySteps, 150)
    }

    func testTimedPauseAutoResumesWhenExpired() {
        engine.pauseCounting(timedMinutes: 30)
        XCTAssertTrue(engine.state.isPaused)
        XCTAssertTrue(timedPause.isTimedPauseActive())

        // Advance 31 minutes
        fakeNowMs += 31 * 60 * 1000
        XCTAssertTrue(timedPause.shouldResumeCounting())
        let resumed = engine.checkTimedPauseExpiry()
        XCTAssertTrue(resumed)
        XCTAssertFalse(engine.state.isPaused)
        XCTAssertFalse(prefs.isPaused)
        XCTAssertEqual(timedPause.getPauseEndTime(), 0)
    }

    func testHourlySlotsRecordedAndPersisted() {
        prefs.hourlyBreakdown = true
        engine.refreshCachedSettings()
        engine.handleCounterReading(100)
        engine.handleCounterReading(450)
        let slots = db.loadSlots(date: engine.state.currentDate)
        let expectedSlot = StepFormatters.dateAndMinuteFor(millis: fakeNowMs).minute / StepsDatabase.slotMinutes
        XCTAssertEqual(slots[expectedSlot >= 0 && expectedSlot < StepsDatabase.slotCount ? expectedSlot : 0], 450)
        XCTAssertEqual(slots.reduce(0, +), 450)
    }

    func testManualStepChangeRecordsAdjustmentAndPersists() {
        engine.handleCounterReading(500)
        let before = engine.state.todaySteps
        engine.applyManualStepChange(newSteps: 1200)
        XCTAssertEqual(engine.state.todaySteps, 1200)
        XCTAssertEqual(prefs.steps, 1200)
        XCTAssertEqual(db.getSumSteps(engine.state.currentDate, engine.state.currentDate), 1200)
        let adjusts = db.loadAdjust(date: engine.state.currentDate)
        XCTAssertEqual(adjusts.count, 1)
        XCTAssertEqual(adjusts[0].delta, 1200 - before)
    }

    func testHistoricalDayEditAddsEndOfDayAdjustmentWhenSlotsExist() {
        var slots = [Int](repeating: 0, count: StepsDatabase.slotCount)
        slots[9] = 3000
        db.addEntry(date: "2026-06-14", steps: 3000)
        db.saveSlots(date: "2026-06-14", slots: slots, dirtyMask: 1 << 9)

        engine.applyManualStepChangeForHistoricalDay(date: "2026-06-14", newSteps: 4500)
        XCTAssertEqual(db.getSumSteps("2026-06-14", "2026-06-14"), 4500)
        let adjusts = db.loadAdjust(date: "2026-06-14")
        XCTAssertEqual(adjusts.count, 1)
        XCTAssertEqual(adjusts[0].minute, 1440)
        XCTAssertEqual(adjusts[0].delta, 1500)
    }

    func testDayRolloverPersistsPreviousDayAndLoadsExistingToday() {
        engine.handleCounterReading(2500)
        let dayOne = engine.state.currentDate
        XCTAssertEqual(db.getSumSteps(dayOne, dayOne), 2500)

        // Pre-seed tomorrow with 4000 steps (e.g. restored/previous session)
        let nextDay = StepFormatters.addDays(StepFormatters.parseDate(dayOne)!, 1)
        let nextDateStr = StepFormatters.dateString(from: nextDay)
        db.addEntry(date: nextDateStr, steps: 4000)

        // Advance clock by 25 hours
        fakeNowMs += 25 * 60 * 60 * 1000
        engine.handleStepUpdate()
        XCTAssertEqual(engine.state.currentDate, nextDateStr)
        XCTAssertEqual(engine.state.todaySteps, 4000)
        XCTAssertEqual(db.getSumSteps(dayOne, dayOne), 2500)
    }

    func testMilestoneNotificationFiresOnce() {
        prefs.milestoneNotificationsEnabled = true
        prefs.dailyGoalTarget = 0
        engine.refreshCachedSettings()
        engine.handleCounterReading(10_500)
        XCTAssertTrue(notif.recordedNotifications.contains(where: { $0.category == "milestone" }))
        let countAfterFirst = notif.recordedNotifications.filter { $0.category == "milestone" }.count
        XCTAssertEqual(countAfterFirst, 1)
        engine.handleCounterReading(11_000)
        XCTAssertEqual(notif.recordedNotifications.filter { $0.category == "milestone" }.count, 1)
    }

    func testDailyGoalAndEncouragingNotifications() {
        prefs.dailyGoalTarget = 10_000
        prefs.dailyGoalNotification = true
        prefs.encouragingNotifications = true
        prefs.encouragingThresholds = [50, 85]
        engine.refreshCachedSettings()

        engine.handleCounterReading(5500) // 55%
        XCTAssertTrue(notif.recordedNotifications.contains(where: { $0.category == "encouraging" }))
        engine.handleCounterReading(9000) // 90%
        XCTAssertTrue(notif.recordedNotifications.contains(where: { $0.id == GoalNotificationEngine.encouragingNotificationId }))
        let encouragingCount = notif.recordedNotifications.filter { $0.category == "encouraging" }.count
        XCTAssertEqual(encouragingCount, 2)

        engine.handleCounterReading(10_200) // 102% -> daily goal
        XCTAssertTrue(notif.recordedNotifications.contains(where: { $0.category == "daily_goal" }))
        XCTAssertTrue(engine.state.goalReachedToday)
    }

    func testImportHoldPreventsDatabaseWrites() {
        engine.handleCounterReading(7000)
        engine.setImportHold(true)
        engine.handleStepUpdate()
        XCTAssertEqual(db.getSumSteps(engine.state.currentDate, engine.state.currentDate), 0)
        engine.setImportHold(false)
        engine.handleStepUpdate()
        XCTAssertEqual(db.getSumSteps(engine.state.currentDate, engine.state.currentDate), 7000)
    }
}
