// SPDX-License-Identifier: GPL-3.0-only
// Pedometer/MotionEngine.swift - Core step counting, hourly slot accumulation, milestone checks, and pause engine.

import Foundation

public struct MotionEngineState: Equatable, Sendable {
    public var todaySteps: Int
    public var currentDate: String
    public var isPaused: Bool
    public var hourlyEnabled: Bool
    public var dailyGoalTarget: Int
    public var baseTotalSteps: Int64
    public var lastNotifiedMilestone: Int64
    public var goalReachedToday: Bool
    public var isImportHold: Bool
    public var vehicleFilterEnabled: Bool
    public var encouragingEnabled: Bool

    public init(
        todaySteps: Int = 0,
        currentDate: String = "",
        isPaused: Bool = false,
        hourlyEnabled: Bool = true,
        dailyGoalTarget: Int = 10000,
        baseTotalSteps: Int64 = 0,
        lastNotifiedMilestone: Int64 = 0,
        goalReachedToday: Bool = false,
        isImportHold: Bool = false,
        vehicleFilterEnabled: Bool = true,
        encouragingEnabled: Bool = true
    ) {
        self.todaySteps = todaySteps
        self.currentDate = currentDate
        self.isPaused = isPaused
        self.hourlyEnabled = hourlyEnabled
        self.dailyGoalTarget = dailyGoalTarget
        self.baseTotalSteps = baseTotalSteps
        self.lastNotifiedMilestone = lastNotifiedMilestone
        self.goalReachedToday = goalReachedToday
        self.isImportHold = isImportHold
        self.vehicleFilterEnabled = vehicleFilterEnabled
        self.encouragingEnabled = encouragingEnabled
    }
}

public final class MotionEngine {
    public static let maxEventAgeMs: Int64 = 12 * 60 * 60 * 1000

    private let database: StepDatabaseProtocol
    private let preferences: AppPreferences
    private let notificationEngine: GoalNotificationEngine
    private let timedPauseManager: TimedPauseManager
    private let nowProvider: () -> Int64
    private let isInVehicleProvider: () -> Bool

    public private(set) var state: MotionEngineState
    public private(set) var slots: [Int]
    public private(set) var slotDirtyMask: UInt64 = 0
    private var lastPedometerCounter: Int = -1
    private var slotWindowStart: Int64 = 0
    private var slotWindowEnd: Int64 = 0
    private var slotWindowSlot: Int = -1
    private var slotWindowDate: String = ""

    public var onStateChanged: ((MotionEngineState) -> Void)?
    public var onNotificationRequested: ((LocalNotificationItem) -> Void)?
    public var onToastRequested: ((String) -> Void)?

    public init(
        database: StepDatabaseProtocol,
        preferences: AppPreferences,
        notificationEngine: GoalNotificationEngine,
        timedPauseManager: TimedPauseManager,
        nowProvider: @escaping () -> Int64 = { StepFormatters.currentMillis() },
        isInVehicleProvider: @escaping () -> Bool = { false }
    ) {
        self.database = database
        self.preferences = preferences
        self.notificationEngine = notificationEngine
        self.timedPauseManager = timedPauseManager
        self.nowProvider = nowProvider
        self.isInVehicleProvider = isInVehicleProvider
        self.state = MotionEngineState()
        self.slots = [Int](repeating: 0, count: StepsDatabase.slotCount)
    }

    public func bootstrap() {
        preferences.refreshDayStartRule()
        let today = todayDateString()
        var date = preferences.date
        var steps = preferences.steps
        if date.isEmpty {
            date = today
            steps = database.getSumSteps(date, date)
            preferences.date = date
            preferences.steps = steps
        }
        refreshCachedSettings()
        state.currentDate = date
        state.todaySteps = steps
        state.isPaused = preferences.isPaused
        seedSlots()
        recalcBaseTotal()
        var lastMilestone = preferences.lastNotifiedMilestone
        if lastMilestone <= 0 {
            let total = state.baseTotalSteps + Int64(state.todaySteps)
            lastMilestone = StepFormatters.milestones.last(where: { $0 <= total }) ?? 0
            preferences.lastNotifiedMilestone = lastMilestone
        }
        state.lastNotifiedMilestone = lastMilestone
        let target = preferences.dailyGoalTarget
        state.goalReachedToday = preferences.dailyGoalNotification && target > 0 && state.todaySteps >= target

        if timedPauseManager.isTimedPauseActive() {
            state.isPaused = true
        } else if timedPauseManager.shouldResumeCounting() {
            resumeCountingAutomatically()
        }
    }

    public func refreshCachedSettings() {
        state.vehicleFilterEnabled = preferences.vehicleFilterEnabled
        state.dailyGoalTarget = preferences.dailyGoalTarget
        state.encouragingEnabled = preferences.encouragingNotifications
        state.hourlyEnabled = preferences.hourlyBreakdown
    }

    public func setHourlyEnabledCached(_ enabled: Bool) {
        state.hourlyEnabled = enabled
    }

    public func todayDateString() -> String {
        preferences.refreshDayStartRule()
        return StepFormatters.todayDateString(rule: preferences.dayStartRule, nowMs: nowProvider())
    }

    /// Processes a raw cumulative pedometer step counter reading (mirrors MotionService.handleEvent).
    public func handleCounterReading(_ value: Int, eventTimestampMs: Int64? = nil, bypassPause: Bool = false) {
        let now = nowProvider()
        if state.isPaused && !bypassPause {
            lastPedometerCounter = value
            return
        }
        refreshCachedSettings()
        let delta = deltaFresh(value)
        if state.vehicleFilterEnabled && isInVehicleProvider() {
            return
        }
        state.todaySteps += delta
        if delta > 0 && state.hourlyEnabled {
            let ts = eventTimestampMs ?? now
            recordSlot(eventMs: ts, delta: delta)
        }
        checkMilestones()

        let target = state.dailyGoalTarget
        if target > 0 && state.todaySteps >= target && !state.goalReachedToday {
            state.goalReachedToday = true
            if let item = notificationEngine.showDailyGoalNotification(target: target) {
                onNotificationRequested?(item)
            }
        }

        if state.encouragingEnabled && !state.goalReachedToday && target > 0 {
            if let item = notificationEngine.showEncouragingNotification(target: target, currentSteps: state.todaySteps) {
                onNotificationRequested?(item)
            }
        }

        handleStepUpdate(nowMs: now)
        flushSlots()
    }

    /// Resets the last counter baseline (e.g., after day rollover or manual step edit).
    public func resetCounterBaseline() {
        lastPedometerCounter = -1
    }

    private func deltaFresh(_ value: Int) -> Int {
        if lastPedometerCounter == -1 || value < lastPedometerCounter {
            lastPedometerCounter = value
            return 0
        }
        let delta = value - lastPedometerCounter
        lastPedometerCounter = value
        return max(0, delta)
    }

    /// Evaluates day rollover and persists current day totals if the logical day changed.
    public func handleStepUpdate(nowMs: Int64? = nil, manualStepCountChange: Bool = false) {
        let now = nowMs ?? nowProvider()
        let todayStr = todayDateString()

        if todayStr != state.currentDate && !state.currentDate.isEmpty {
            if !state.isImportHold {
                database.addEntry(date: state.currentDate, steps: state.todaySteps)
                flushSlots()
            }
            let existingSteps = database.getSumSteps(todayStr, todayStr)
            let isNewDay = existingSteps == 0
            state.todaySteps = existingSteps
            lastPedometerCounter = -1

            if todayStr > state.currentDate {
                if isNewDay {
                    state.goalReachedToday = false
                    notificationEngine.resetEncouragingNotificationFlags()
                } else {
                    let target = preferences.dailyGoalTarget
                    state.goalReachedToday = target > 0 && state.todaySteps >= target
                }
            } else {
                let target = preferences.dailyGoalTarget
                state.goalReachedToday = target > 0 && state.todaySteps >= target
            }
            state.currentDate = todayStr
            seedSlots()
            preferences.date = state.currentDate
            preferences.steps = state.todaySteps
            recalcBaseTotal()
            checkMilestones()
        }

        preferences.steps = state.todaySteps
        preferences.date = state.currentDate
        if !state.isImportHold {
            database.addEntry(date: state.currentDate, steps: state.todaySteps)
            flushSlots()
        }
        _ = manualStepCountChange
        onStateChanged?(state)
    }

    // MARK: - Manual Step Editing (with Hourly Adjustments)

    public func applyManualStepChange(newSteps: Int, nowMs: Int64? = nil) {
        let clamped = max(0, newSteps)
        let diff = clamped - state.todaySteps
        if diff != 0 && state.hourlyEnabled && !state.currentDate.isEmpty {
            let now = nowMs ?? nowProvider()
            let minute = StepFormatters.dateAndMinuteFor(millis: now).minute
            database.addAdjust(date: state.currentDate, minute: minute, delta: diff)
        }
        state.todaySteps = clamped
        lastPedometerCounter = -1
        preferences.steps = state.todaySteps
        checkMilestones()
        handleStepUpdate(nowMs: nowMs, manualStepCountChange: true)
    }

    public func applyManualStepChangeForHistoricalDay(date: String, newSteps: Int) {
        let clamped = max(0, newSteps)
        let previous = database.getSumSteps(date, date)
        database.addEntry(date: date, steps: clamped)
        let delta = clamped - previous
        if delta != 0 && database.hasSlots(date: date) {
            database.addAdjust(date: date, minute: 24 * 60, delta: delta)
        }
        recalcBaseTotal()
    }

    public func setImportHold(_ hold: Bool) {
        state.isImportHold = hold
        if hold {
            slotDirtyMask = 0
            invalidateSlotWindow()
        }
    }

    public func forceUpdate(todaySteps: Int? = nil, date: String? = nil) {
        if let s = todaySteps {
            state.todaySteps = s
            state.isImportHold = false
        }
        if let d = date, !d.isEmpty {
            state.currentDate = d
        }
        lastPedometerCounter = -1
        preferences.steps = state.todaySteps
        preferences.date = state.currentDate
        if todaySteps != nil {
            seedSlots()
            state.lastNotifiedMilestone = preferences.lastNotifiedMilestone
            let target = preferences.dailyGoalTarget
            state.goalReachedToday = preferences.dailyGoalNotification && target > 0 && state.todaySteps >= target
        }
        handleStepUpdate()
        recalcBaseTotal()
        checkMilestones()
    }

    // MARK: - Pause / Resume / Timed Pause

    public func pauseCounting(timedMinutes: Int? = nil, resumeAtMs: Int64? = nil, suppressToast: Bool = false) {
        state.isPaused = true
        preferences.isPaused = true
        if let endMs = resumeAtMs {
            let minutes = timedMinutes ?? max(1, Int((endMs - nowProvider() + 59_999) / 60_000))
            if endMs > nowProvider() {
                timedPauseManager.setPauseEndTime(endTimeMillis: endMs, durationMinutes: minutes)
            } else {
                timedPauseManager.clearPauseEndTime()
            }
        } else if let mins = timedMinutes {
            let endMs = nowProvider() + Int64(mins) * 60_000
            timedPauseManager.setPauseEndTime(endTimeMillis: endMs, durationMinutes: mins)
        } else {
            timedPauseManager.clearPauseEndTime()
            if !suppressToast {
                onToastRequested?("Step counting paused")
            }
        }
        onStateChanged?(state)
    }

    public func resumeCounting(suppressToast: Bool = false) {
        state.isPaused = false
        preferences.isPaused = false
        timedPauseManager.clearPauseEndTime()
        if !suppressToast {
            onToastRequested?("Step counting resumed")
        }
        onStateChanged?(state)
    }

    public func resumeCountingAutomatically() {
        timedPauseManager.clearPauseEndTime()
        state.isPaused = false
        preferences.isPaused = false
        lastPedometerCounter = -1
        onStateChanged?(state)
        onToastRequested?("Step counting resumed automatically")
    }

    public func checkTimedPauseExpiry() -> Bool {
        if state.isPaused && timedPauseManager.shouldResumeCounting() {
            resumeCountingAutomatically()
            return true
        }
        return false
    }

    // MARK: - Slots

    public func recordSlot(eventMs: Int64, delta: Int) {
        let slot = slotFor(eventMs: eventMs)
        slots[slot] += delta
        slotDirtyMask |= (1 << UInt64(slot))
    }

    public func slotFor(eventMs: Int64) -> Int {
        if slotWindowDate == state.currentDate && eventMs >= slotWindowStart && eventMs < slotWindowEnd && slotWindowSlot >= 0 {
            return slotWindowSlot
        }
        var cal = Calendar(identifier: .gregorian)
        let d = Date(timeIntervalSince1970: Double(eventMs) / 1000.0)
        let comps = cal.dateComponents([.year, .month, .day, .hour], from: d)
        var startComps = DateComponents()
        startComps.year = comps.year
        startComps.month = comps.month
        startComps.day = comps.day
        startComps.hour = comps.hour
        startComps.minute = 0
        startComps.second = 0
        let startDate = cal.date(from: startComps) ?? d
        let endDate = startDate.addingTimeInterval(3600)
        slotWindowStart = Int64(startDate.timeIntervalSince1970 * 1000.0)
        slotWindowEnd = Int64(endDate.timeIntervalSince1970 * 1000.0)
        slotWindowDate = state.currentDate
        let (date, minute) = StepFormatters.dateAndMinuteFor(millis: eventMs)
        if date == state.currentDate {
            slotWindowSlot = max(0, min(StepsDatabase.slotCount - 1, minute / StepsDatabase.slotMinutes))
        } else if date > state.currentDate {
            slotWindowSlot = StepsDatabase.slotCount - 1
        } else {
            slotWindowSlot = 0
        }
        return slotWindowSlot
    }

    public func invalidateSlotWindow() {
        slotWindowStart = 0
        slotWindowEnd = 0
        slotWindowSlot = -1
        slotWindowDate = ""
    }

    public func seedSlots() {
        let loaded = database.loadSlots(date: state.currentDate)
        if loaded.count == StepsDatabase.slotCount {
            slots = loaded
        } else {
            slots = [Int](repeating: 0, count: StepsDatabase.slotCount)
        }
        slotDirtyMask = 0
        invalidateSlotWindow()
    }

    public func flushSlots() {
        if slotDirtyMask == 0 || !state.hourlyEnabled { return }
        let dirty = slotDirtyMask
        database.saveSlots(date: state.currentDate, slots: slots, dirtyMask: dirty)
        slotDirtyMask &= ~dirty
    }

    public func recalcBaseTotal() {
        let tracked = state.currentDate.isEmpty ? todayDateString() : state.currentDate
        let totalOther = database.totalStepsExcluding(tracked)
        state.baseTotalSteps = totalOther
        preferences.baseTotalSteps = totalOther
    }

    public func checkMilestones() {
        let total = state.baseTotalSteps + Int64(state.todaySteps)
        guard let crossed = StepFormatters.milestones.last(where: { $0 > state.lastNotifiedMilestone && $0 <= total }) else {
            return
        }
        state.lastNotifiedMilestone = crossed
        preferences.lastNotifiedMilestone = crossed
        if preferences.milestoneNotificationsEnabled {
            let item = notificationEngine.showMilestoneNotification(milestone: crossed)
            onNotificationRequested?(item)
        }
    }

    public func clearHourlyDataInMemoryAndDb() {
        slots = [Int](repeating: 0, count: StepsDatabase.slotCount)
        slotDirtyMask = 0
        invalidateSlotWindow()
        database.clearAllHourly()
    }
}
