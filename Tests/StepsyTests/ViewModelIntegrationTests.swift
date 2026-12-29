// SPDX-License-Identifier: GPL-3.0-only
// ViewModelIntegrationTests.swift - End-to-end ViewModel state transitions across Home, Reports, Goals, Settings, Backup, Achievements.

import XCTest
@testable import StepsyCore

@MainActor
final class ViewModelIntegrationTests: XCTestCase {
    private func makeEnv(now: Date = StepFormatters.utcDate(year: 2026, month: 6, day: 15).addingTimeInterval(10 * 3600)) throws -> AppEnvironment {
        let suite = "com.maureranton.stepsy.tests.vm.\(UUID().uuidString)"
        let prefs = AppPreferences(suiteName: suite)
        prefs.clearAllForTests()
        prefs.onboardingCompleted = true
        prefs.dailyGoalTarget = 10000
        prefs.hourlyBreakdown = true
        let db = try StepsDatabase.makeInMemory(todayProvider: { "2026-06-15" })
        let pedometer = SimulatedPedometerProvider(initialSteps: 0)
        let nowMs = Int64(now.timeIntervalSince1970 * 1000.0)
        let env = AppEnvironment(
            preferences: prefs,
            database: db,
            pedometer: pedometer,
            nowProvider: { nowMs },
            isSimulatorMode: true,
            isUITestMode: true
        )
        return env
    }

    func testHomeViewModelNavigationAndEditing() throws {
        let env = try makeEnv()
        env.preferences.steps = 6000
        env.preferences.date = "2026-06-15"
        env.database.addEntry(date: "2026-06-15", steps: 6000)
        env.database.addEntry(date: "2026-06-14", steps: 8500)
        env.database.addEntry(date: "2026-06-10", steps: 11000)
        env.database.addEntry(date: "2025-07-01", steps: 9000)
        env.motionEngine.bootstrap()
        env.motionEngine.handleCounterReading(0)

        let vm = HomeViewModel(env: env, nowProvider: { Date(timeIntervalSince1970: 1_781_500_400) })
        vm.refreshAll()
        XCTAssertEqual(vm.steps, 6000)
        XCTAssertEqual(vm.summary.steps, 6000)
        XCTAssertFalse(vm.showTodayButton)

        // Week containing Monday Jun 15 has only Jun 15 (6000)
        vm.selectFilter(.range(.week))
        XCTAssertTrue(vm.showTodayButton)
        XCTAssertEqual(vm.summary.steps, 6000)

        // Month range Jun 1..Jun 30 includes Jun 10, Jun 14, Jun 15
        vm.selectFilter(.range(.month))
        XCTAssertEqual(vm.summary.steps, 25500)

        // Enter day mode via swipe backward from Today
        vm.jumpToToday()
        vm.moveSelection(direction: -1)
        XCTAssertEqual(vm.pickedDay, StepFormatters.parseDate("2026-06-14"))
        XCTAssertEqual(vm.summary.steps, 8500)

        // Edit historical day
        vm.requestStepEdit(newSteps: 9500)
        XCTAssertEqual(vm.pendingDecreaseValue, nil)
        XCTAssertEqual(env.database.getSumSteps("2026-06-14", "2026-06-14"), 9500)

        // Edit today downward triggers confirmation
        vm.jumpToToday()
        vm.requestStepEdit(newSteps: 4000)
        XCTAssertEqual(vm.pendingDecreaseValue, 4000)
        vm.confirmPendingDecrease()
        XCTAssertNil(vm.pendingDecreaseValue)
        XCTAssertEqual(vm.steps, 4000)
        XCTAssertEqual(env.database.getSumSteps("2026-06-15", "2026-06-15"), 4000)

        // Pause and resume
        vm.togglePause()
        XCTAssertTrue(vm.paused)
        vm.togglePause()
        XCTAssertFalse(vm.paused)

        // Switch chart views
        vm.setChartView(.monthly)
        XCTAssertNotNil(vm.monthlyChart)
        vm.setChartView(.hourly)
        XCTAssertTrue(vm.hourlyMode)
        vm.toggleChartLine()
        XCTAssertTrue(vm.chartLine)
    }

    func testReportsViewModelPeriodAndCustomRange() throws {
        let env = try makeEnv()
        env.database.addEntry(date: "2026-06-10", steps: 7000)
        env.database.addEntry(date: "2026-06-14", steps: 9000)
        env.database.addEntry(date: "2026-06-15", steps: 12000)
        env.preferences.steps = 12000
        env.preferences.date = "2026-06-15"

        let vm = ReportsViewModel(env: env, nowProvider: { Date(timeIntervalSince1970: 1_781_500_400) })
        vm.load()
        XCTAssertTrue(vm.hasHistory)
        XCTAssertEqual(vm.report?.totalSteps, 28000)

        vm.switchKind(.month)
        XCTAssertEqual(vm.kind, .month)
        XCTAssertEqual(vm.report?.period.kind, .month)

        vm.switchKind(.year)
        XCTAssertEqual(vm.kind, .year)

        // Custom range picker
        vm.openCustomRangePicker()
        vm.pickerApplyPreset(days: 7)
        XCTAssertEqual(vm.pickerSpanDays, 7)
        XCTAssertTrue(vm.isPickerValid)
        vm.confirmPicker()
        XCTAssertEqual(vm.kind, .custom)
        XCTAssertEqual(vm.report?.period.days, 7)
    }

    func testSettingsAndDailyGoalsViewModels() throws {
        let env = try makeEnv()
        let settings = SettingsViewModel(env: env, nowProvider: { Date(timeIntervalSince1970: 1_781_500_400) })
        settings.load()
        settings.setHeight(cm: 175)
        settings.setWeightFromInput("80")
        settings.setUnitSystem("imperial")
        XCTAssertTrue(settings.isImperial)
        XCTAssertEqual(settings.weight, 80, accuracy: 0.1)
        settings.setDayStartHour(2)
        XCTAssertEqual(env.preferences.dayStartHour, 2)
        settings.setHourlyBreakdown(enabled: false, clearData: true)
        XCTAssertFalse(env.preferences.hourlyBreakdown)

        let goals = DailyGoalsViewModel(env: env)
        goals.load()
        goals.setGoal(7500)
        XCTAssertEqual(env.preferences.dailyGoalTarget, 7500)
        goals.selectReminderCount(two: true)
        XCTAssertTrue(goals.twoReminders)
        XCTAssertEqual(env.preferences.encouragingThresholds, [50, 85])
        goals.setStepNotificationChoice(3)
        XCTAssertTrue(env.preferences.liveNotification)
    }

    func testBackupViewModelRoundTripAndAchievementsViewModel() throws {
        let env = try makeEnv()
        env.database.addEntry(date: "2026-06-15", steps: 10500)
        env.preferences.steps = 10500
        env.preferences.date = "2026-06-15"

        let backupVM = BackupViewModel(env: env, nowProvider: { Date(timeIntervalSince1970: 1_781_500_400) })
        backupVM.load()
        let json = backupVM.exportFullJSON()
        env.database.clearAllAndInsert(entries: [], slots: [:], adjustments: [])
        backupVM.inspectImportFile(data: json)
        XCTAssertEqual(backupVM.pendingImportFormat, .full)
        let outcome = backupVM.confirmPendingImport()
        if case .imported(let rows, _, _) = outcome {
            XCTAssertEqual(rows, 1)
        } else {
            XCTFail("Expected imported outcome")
        }

        let achVM = AchievementsViewModel(env: env)
        achVM.load(initialMilestone: 10_000)
        XCTAssertFalse(achVM.isEmptyOrNoData)
        XCTAssertEqual(achVM.totalSteps, 10500)
        XCTAssertEqual(achVM.openMilestoneId, 10_000)
        achVM.toggleMilestoneNotifications()
        XCTAssertFalse(env.preferences.milestoneNotificationsEnabled)
    }

    func testStreakCalculatorAndOnboardingViewModel() throws {
        let env = try makeEnv()
        env.database.addEntry(date: "2026-06-15", steps: 11000)
        env.database.addEntry(date: "2026-06-14", steps: 10500)
        env.database.addEntry(date: "2026-06-13", steps: 10000)
        env.database.addEntry(date: "2026-06-12", steps: 5000)
        let today = StepFormatters.parseDate("2026-06-15")!
        let streak = StreakCalculator.calculateGoalStreak(database: env.database, dailyGoalTarget: 10000, today: today)
        XCTAssertEqual(streak?.0, 3)
        XCTAssertTrue(streak?.1.contains("3 days streak") ?? false)

        env.preferences.onboardingCompleted = false
        let onb = OnboardingViewModel(env: env)
        XCTAssertEqual(onb.currentStep, .welcome)
        onb.next()
        onb.next()
        onb.next()
        onb.next()
        onb.finish()
        XCTAssertTrue(env.preferences.onboardingCompleted)
    }
}
