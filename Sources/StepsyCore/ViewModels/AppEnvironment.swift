// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/AppEnvironment.swift - Central dependency container wiring Core engines, preferences, database, and simulator support.

import Foundation

public final class AppEnvironment {
    public let preferences: AppPreferences
    public let database: StepDatabaseProtocol
    public let reportDataStore: ReportDataStore
    public let homeBuilder: HomeBuilder
    public let achievementsCache: AchievementsCacheUtil
    public let notificationEngine: GoalNotificationEngine
    public let timedPauseManager: TimedPauseManager
    public let backupPrefsStore: BackupPrefsStore
    public let backupScheduler: BackupScheduler
    public let backupImport: BackupImport
    public let motionEngine: MotionEngine
    public let pedometer: PedometerProvider
    public let widgetCoordinator: WidgetUpdateCoordinator
    public let isSimulatorMode: Bool
    public let isUITestMode: Bool

    public init(
        preferences: AppPreferences,
        database: StepDatabaseProtocol,
        pedometer: PedometerProvider,
        nowProvider: @escaping () -> Int64 = { StepFormatters.currentMillis() },
        firstInstallMs: Int64? = nil,
        isSimulatorMode: Bool = false,
        isUITestMode: Bool = false
    ) {
        self.preferences = preferences
        self.database = database
        self.pedometer = pedometer
        self.widgetCoordinator = WidgetUpdateCoordinator()
        self.isSimulatorMode = isSimulatorMode
        self.isUITestMode = isUITestMode

        self.reportDataStore = ReportDataStore(database: database, preferences: preferences)
        self.homeBuilder = HomeBuilder(database: database, preferences: preferences)
        self.achievementsCache = AchievementsCacheUtil()
        self.notificationEngine = GoalNotificationEngine(preferences: preferences, nowProvider: { Date(timeIntervalSince1970: Double(nowProvider()) / 1000.0) })
        self.timedPauseManager = TimedPauseManager(nowMsProvider: nowProvider)
        self.backupPrefsStore = BackupPrefsStore()
        self.backupScheduler = BackupScheduler(preferences: preferences, database: database)
        self.backupImport = BackupImport(database: database, preferences: preferences)
        self.motionEngine = MotionEngine(
            database: database,
            preferences: preferences,
            notificationEngine: notificationEngine,
            timedPauseManager: timedPauseManager,
            nowProvider: nowProvider
        )
        _ = firstInstallMs
    }

    public static func makeLive() -> AppEnvironment {
        let prefs = AppPreferences()
        let db: StepDatabaseProtocol
        do {
            db = try StepsDatabase.makeDefault()
        } catch {
            db = try! StepsDatabase.makeInMemory()
        }
        let env = ProcessInfo.processInfo.environment
        let isUITest = env["STEPSY_UI_TEST_MODE"] == "1"
        let pedometer: PedometerProvider
        if isUITest || !CMPedometerAvailable() {
            pedometer = SimulatedPedometerProvider(
                available: true,
                distanceAvailable: true,
                authorizationStatus: .authorized,
                initialSteps: 0
            )
        } else {
            pedometer = CoreMotionPedometerProvider()
        }
        if isUITest {
            prefs.onboardingCompleted = true
            prefs.clearAllForTests()
            prefs.onboardingCompleted = true
            prefs.dailyGoalTarget = 10000
            prefs.theme = "system"
            prefs.unitSystem = .metric
            prefs.height = 180
            prefs.weight = 70
            prefs.hourlyBreakdown = true
            prefs.encouragingNotifications = true
            prefs.dailyGoalNotification = true
            prefs.lastNotifiedMilestone = 0
            prefs.lastSeenAnnouncementVersion = AnnouncementManager.currentAnnouncement.id
            prefs.starPromptHandled = true
            prefs.hintsDisabled = true
            prefs.refreshDayStartRule()

            let todayStr = StepFormatters.todayDateString(rule: prefs.dayStartRule)
            let today = StepFormatters.parseDate(todayStr) ?? StepFormatters.startOfDayUTC(Date())
            let seededDays: [(Int, Int)] = [
                (-6, 8420), (-5, 11250), (-4, 6340), (-3, 12890),
                (-2, 10120), (-1, 9560), (0, 6240),
            ]
            var entries: [(String, Int)] = []
            var slots: [String: [Int]] = [:]
            for (offset, steps) in seededDays {
                let d = StepFormatters.addDays(today, offset)
                let ds = StepFormatters.dateString(from: d)
                entries.append((ds, steps))
                var daySlots = [Int](repeating: 0, count: StepsDatabase.slotCount)
                let perSlot = steps / 8
                for h in 8..<16 {
                    daySlots[h] = perSlot + (h == 10 ? 1500 : 0)
                }
                daySlots[13] += steps - daySlots.reduce(0, +)
                slots[ds] = daySlots
            }
            db.clearAllAndInsert(entries: entries, slots: slots, adjustments: [])
            let total = Int64(db.getSumSteps("2000-01-01", "9999-12-31"))
            prefs.steps = 6240
            prefs.date = StepFormatters.dateString(from: today)
            prefs.baseTotalSteps = max(0, total - 6240)
            prefs.lastNotifiedMilestone = StepFormatters.milestones.last(where: { $0 <= total }) ?? 0
        }
        let sim = env["SIMULATOR_UDID"] != nil || env["XCTestConfigurationFilePath"] != nil
        return AppEnvironment(
            preferences: prefs,
            database: db,
            pedometer: pedometer,
            isSimulatorMode: sim || isUITest,
            isUITestMode: isUITest
        )
    }

    private static func CMPedometerAvailable() -> Bool {
        CoreMotionPedometerProvider().isStepCountingAvailable
    }

    public func startMotionTracking() {
        motionEngine.bootstrap()
        let startOfDay = Calendar.current.startOfDay(for: Date())
        if let sim = pedometer as? SimulatedPedometerProvider {
            sim.startUpdates(from: startOfDay) { [weak self] result in
                guard let self = self, case .success(let snap) = result else { return }
                self.motionEngine.handleCounterReading(snap.steps)
            }
        } else {
            pedometer.startUpdates(from: startOfDay) { [weak self] result in
                guard let self = self, case .success(let snap) = result else { return }
                self.motionEngine.handleCounterReading(snap.steps)
            }
        }
    }

    public func stopMotionTracking() {
        pedometer.stopUpdates()
    }
}
