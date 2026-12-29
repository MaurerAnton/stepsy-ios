// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/SettingsViewModel.swift - Settings screen state, dialogs, validation, and debug tools.

import Foundation
import Combine

@MainActor
public final class SettingsViewModel: ObservableObject {
    public enum ActiveDialog: Equatable, Sendable {
        case heightMetric
        case heightImperial
        case stepLength
        case weight
        case unitSystem
        case dayStartHour
        case dateFormat
        case firstDayOfWeek
        case language
        case hourlyOff
        case restoreHints
        case mockData
        case clearData
    }

    private let env: AppEnvironment
    private let nowProvider: () -> Date

    @Published public var activeDialog: ActiveDialog?
    @Published public var theme: String = "system"
    @Published public var height: Int = 180
    @Published public var weight: Float = 70.0
    @Published public var stepLength: Float = 74.7
    @Published public var unitSystem: UnitSystem = .metric
    @Published public var dateFormat: String = "yyyy-MM-dd"
    @Published public var firstDayOfWeek: Int = 2
    @Published public var dayStartHour: Int = 0
    @Published public var hourlyBreakdown: Bool = true
    @Published public var vehicleFilterEnabled: Bool = true
    @Published public var toastMessage: String?

    public static let dateFormatOptions: [(value: String, label: String)] = [
        ("yyyy-MM-dd", "2012-12-31"),
        ("dd.MM.yyyy", "31.12.2012"),
        ("MM/dd/yyyy", "12/31/2012"),
        ("dd/MM/yyyy", "31/12/2012"),
        ("dd-MM-yyyy", "31-12-2012"),
    ]

    public static let weekdayOptions: [(value: Int, label: String)] = [
        (DayOfWeek.sunday.calendarDay, "Sunday"),
        (DayOfWeek.monday.calendarDay, "Monday"),
        (DayOfWeek.saturday.calendarDay, "Saturday"),
    ]

    public static let themeOptions: [(value: String, label: String)] = [
        ("system", "System"),
        ("light", "Light"),
        ("dark", "Dark"),
    ]

    public static let unitOptions: [(value: String, label: String)] = [
        ("metric", "Metric"),
        ("imperial", "Imperial"),
    ]

    public init(env: AppEnvironment, nowProvider: @escaping () -> Date = { Date() }) {
        self.env = env
        self.nowProvider = nowProvider
    }

    public func load() {
        let p = env.preferences
        self.theme = p.theme
        self.height = p.height
        self.weight = p.weight
        self.stepLength = p.stepLength
        self.unitSystem = p.unitSystem
        self.dateFormat = p.dateFormatString
        self.firstDayOfWeek = p.firstDayOfWeek
        self.dayStartHour = p.dayStartHour
        self.hourlyBreakdown = p.hourlyBreakdown
        self.vehicleFilterEnabled = p.vehicleFilterEnabled
    }

    public var isImperial: Bool { unitSystem == .imperial }

    public var heightSummary: String {
        StepFormatters.heightDisplay(cm: height, imperial: isImperial)
    }

    public var stepLengthIsDefault: Bool {
        let estimated = StepFormatters.estimatedStepLengthCm(heightCm: height)
        return abs(stepLength - estimated) < 0.01
    }

    public var stepLengthSummary: String {
        let val = stepLengthIsDefault ? StepFormatters.estimatedStepLengthCm(heightCm: height) : stepLength
        return StepFormatters.stepLengthDisplay(cm: val, imperial: isImperial, isDefault: stepLengthIsDefault)
    }

    public var weightSummary: String {
        StepFormatters.weightDisplay(kg: weight, imperial: isImperial)
    }

    public var themeSummary: String {
        Self.themeOptions.first(where: { $0.value == theme })?.label ?? theme
    }

    public var unitSummary: String {
        Self.unitOptions.first(where: { $0.value == unitSystem.rawValue })?.label ?? unitSystem.rawValue
    }

    public var dateFormatSummary: String { dateFormat }

    public var firstDaySummary: String {
        Self.weekdayOptions.first(where: { $0.value == firstDayOfWeek })?.label ?? "\(firstDayOfWeek)"
    }

    public var dayStartSummary: String {
        StepFormatters.timeLabel(minuteOfDay: dayStartHour * 60, use24Hour: true)
    }

    public var dayStartOptions: [(value: Int, label: String)] {
        StepFormatters.dayStartPresets.map { ($0, StepFormatters.timeLabel(minuteOfDay: $0 * 60, use24Hour: true)) }
    }

    // MARK: - Mutations

    public func setTheme(_ mode: String) {
        env.preferences.theme = mode
        self.theme = mode
    }

    public func setHeight(cm: Int) {
        guard (1...250).contains(cm) else { return }
        env.preferences.height = cm
        self.height = cm
        self.stepLength = env.preferences.stepLength
    }

    public func setStepLength(cm: Float?) {
        env.preferences.stepLengthOverride = cm
        self.stepLength = env.preferences.stepLength
    }

    public func setWeightFromInput(_ input: String) {
        let kg = StepFormatters.bodyWeightToKg(input: input, imperial: isImperial)
        guard kg >= 1.0 else { return }
        env.preferences.weight = kg
        self.weight = kg
    }

    public func setUnitSystem(_ raw: String) {
        let sys = raw == "imperial" ? UnitSystem.imperial : UnitSystem.metric
        env.preferences.unitSystem = sys
        self.unitSystem = sys
    }

    public func setDateFormat(_ fmt: String) {
        env.preferences.dateFormatString = fmt
        self.dateFormat = fmt
    }

    public func setFirstDayOfWeek(_ calDay: Int) {
        env.preferences.firstDayOfWeek = calDay
        self.firstDayOfWeek = calDay
    }

    public func setDayStartHour(_ hour: Int) {
        let nowMs = Int64(nowProvider().timeIntervalSince1970 * 1000.0)
        let switchAt = env.preferences.setDayStart(newHour: hour, nowMs: nowMs)
        self.dayStartHour = env.preferences.dayStartHour
        env.reportDataStore.invalidate()
        if env.preferences.backupFrequency > 0 {
            env.backupPrefsStore.nextBackupTime = BackupScheduler.nextBackupTimestampMs(
                intervalDays: env.preferences.backupFrequency,
                dayStartHour: env.preferences.dayStartHour,
                nowMs: nowMs
            )
        }
        if switchAt - nowMs > 60_000 {
            let df = DateFormatter()
            df.dateFormat = "HH:mm"
            let nowDate = Date(timeIntervalSince1970: Double(nowMs) / 1000.0)
            let triggerDate = Date(timeIntervalSince1970: Double(switchAt) / 1000.0)
            let at = df.string(from: triggerDate)
            let sameDay = Calendar.current.isDate(nowDate, inSameDayAs: triggerDate)
            let raw = sameDay ? "New day start applies from \(at)." : "New day start applies tomorrow at \(at)."
            toastMessage = raw.prefix(1).uppercased() + raw.dropFirst()
        }
    }

    public func setHourlyBreakdown(enabled: Bool, clearData: Bool = false) {
        env.preferences.hourlyBreakdown = enabled
        self.hourlyBreakdown = enabled
        if !enabled && clearData {
            env.motionEngine.clearHourlyDataInMemoryAndDb()
            env.reportDataStore.invalidate()
        } else if !enabled {
            env.motionEngine.setHourlyEnabledCached(false)
        }
    }

    public func setVehicleFilter(_ enabled: Bool) {
        env.preferences.vehicleFilterEnabled = enabled
        self.vehicleFilterEnabled = enabled
    }

    public func restoreHints() {
        HintManager(preferences: env.preferences).restoreHints()
        toastMessage = "Hints restored"
    }

    public func generateMockData(days: Int, hourly: Bool, effort: WalkEffort, focus: WalkFocus) {
        let todaySteps = MilestoneSeedGenerator.generateAndStore(
            database: env.database,
            preferences: env.preferences,
            days: days,
            hourly: hourly,
            effort: effort,
            focus: focus,
            now: nowProvider()
        )
        env.motionEngine.forceUpdate(todaySteps: todaySteps, date: StepFormatters.dateString(from: nowProvider()))
        env.reportDataStore.invalidate()
        toastMessage = "Mock data generated"
    }

    public func clearAllSteps() {
        env.database.clearAllAndInsert(entries: [], slots: [:], adjustments: [])
        let today = StepFormatters.dateString(from: nowProvider())
        env.preferences.steps = 0
        env.preferences.date = today
        env.preferences.lastNotifiedMilestone = 0
        env.preferences.baseTotalSteps = 0
        env.motionEngine.forceUpdate(todaySteps: 0, date: today)
        env.reportDataStore.invalidate()
        toastMessage = "All step data cleared"
    }

    public func clearSettings() {
        let clearable: [String] = [
            "theme", "height", "weight", "step_length", "unit_system", "date_format",
            "first_day_of_week", "vehicle_filter_enabled", "hourly_breakdown",
            "backup_location_uri", "backup_frequency", "backup_retention",
            "daily_goal_notification", "daily_goal_target", "daily_goal_notification_progressbar",
            "encouraging_notifications", "encouraging_thresholds", "encouraging_state",
            "milestone_notifications_enabled", "star_prompt_handled", "last_prompt_shown_ms",
            "setup_card_dismissed",
        ]
        for key in clearable {
            UserDefaults.standard.removeObject(forKey: key)
            UserDefaults(suiteName: "com.maureranton.stepsy.preferences")?.removeObject(forKey: key)
        }
        env.preferences.clearAllForTests()
        env.preferences.onboardingCompleted = true
        load()
        toastMessage = "Settings cleared"
    }

    public func clearHints() {
        HintManager(preferences: env.preferences).restoreHints()
        toastMessage = "Hints reset"
    }
}
