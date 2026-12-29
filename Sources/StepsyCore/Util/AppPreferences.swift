// SPDX-License-Identifier: GPL-3.0-only
// Util/AppPreferences.swift - Persistent preferences store matching app_preferences DataStore keys and semantics.

import Foundation

public struct ExportedSetting: Codable, Equatable, Sendable {
    public let key: String
    public let type: String
    public let value: SettingValue

    public init(key: String, type: String, value: SettingValue) {
        self.key = key
        self.type = type
        self.value = value
    }
}

public enum SettingValue: Codable, Equatable, Sendable {
    case bool(Bool)
    case int(Int)
    case long(Int64)
    case float(Double)
    case string(String)
    case stringSet([String])

    public var stringValue: String? {
        switch self {
        case .string(let s): return s
        default: return nil
        }
    }

    public var intValue: Int? {
        switch self {
        case .int(let i): return i
        case .long(let l): return Int(l)
        case .float(let d): return Int(d)
        case .string(let s): return Int(s)
        default: return nil
        }
    }

    public var longValue: Int64? {
        switch self {
        case .long(let l): return l
        case .int(let i): return Int64(i)
        case .string(let s): return Int64(s)
        default: return nil
        }
    }

    public var floatValue: Double? {
        switch self {
        case .float(let d): return d
        case .int(let i): return Double(i)
        case .long(let l): return Double(l)
        case .string(let s): return Double(s)
        default: return nil
        }
    }

    public var boolValue: Bool? {
        switch self {
        case .bool(let b): return b
        default: return nil
        }
    }
}

public final class AppPreferences {
    public static let exportExcludedKeys: Set<String> = [
        "STEPS", "DATE", "base_total_steps", "last_notified_milestone",
        "encouraging_state", "is_paused", "app_version_code", "onboarding_completed",
        "setup_card_dismissed", "last_seen_announcement_version", "star_prompt_handled",
        "last_prompt_shown_ms", "hints_seen", "hints_disabled",
        "backup_location_uri", "backup_frequency", "backup_retention",
        "day_start_prev_hour", "day_start_switch_ms",
    ]

    public static let defaultEncouragingThresholds: Set<Int> = [85]

    private let defaults: UserDefaults
    private let suiteName: String
    private let lock = NSLock()
    private var currentDayStartRule: DayStartRule
    private var listeners: [UUID: () -> Void] = [:]

    public init(suiteName: String = "com.maureranton.stepsy.preferences") {
        self.suiteName = suiteName
        if let suite = UserDefaults(suiteName: suiteName) {
            self.defaults = suite
        } else {
            self.defaults = .standard
        }
        let hour = self.defaults.object(forKey: "day_start_hour") as? Int ?? 0
        let prev = self.defaults.object(forKey: "day_start_prev_hour") as? Int ?? 0
        let sw = self.defaults.object(forKey: "day_start_switch_ms") as? Int64 ?? 0
        self.currentDayStartRule = DayStartRule(hour: hour, prevHour: prev, switchMs: sw)
    }

    // MARK: - Observation

    @discardableResult
    public func addListener(_ onChange: @escaping () -> Void) -> UUID {
        let id = UUID()
        lock.lock()
        listeners[id] = onChange
        lock.unlock()
        return id
    }

    public func removeListener(_ id: UUID) {
        lock.lock()
        listeners.removeValue(forKey: id)
        lock.unlock()
    }

    public func notifyListeners() {
        lock.lock()
        let callbacks = Array(listeners.values)
        lock.unlock()
        for cb in callbacks {
            cb()
        }
    }

    public func clearAllForTests() {
        lock.lock()
        let dict = defaults.dictionaryRepresentation()
        for key in dict.keys where key.hasPrefix("stepsy_") || Self.allKnownKeys.contains(key) {
            defaults.removeObject(forKey: key)
        }
        lock.unlock()
        currentDayStartRule = DayStartRule()
        notifyListeners()
    }

    // MARK: - Raw Accessors

    private func string(_ key: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if let direct = defaults.string(forKey: key) {
            return direct
        }
        if let val = defaults.object(forKey: key) {
            if let num = val as? NSNumber {
                return num.stringValue
            }
            if let n = val as? Int64 {
                return StepFormatters.dateString(from: Date(timeIntervalSince1970: Double(n) / 1000.0))
            }
        }
        return nil
    }

    private func setString(_ key: String, _ value: String?) {
        lock.lock()
        if let v = value {
            defaults.set(v, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
        lock.unlock()
        notifyListeners()
    }

    private func int(_ key: String, default def: Int) -> Int {
        lock.lock()
        defer { lock.unlock() }
        if let n = defaults.object(forKey: key) as? NSNumber {
            return n.intValue
        }
        if let s = defaults.string(forKey: key), let parsed = Int(s) {
            return parsed
        }
        return def
    }

    private func setInt(_ key: String, _ value: Int) {
        lock.lock()
        defaults.set(value, forKey: key)
        lock.unlock()
        notifyListeners()
    }

    private func int64(_ key: String, default def: Int64) -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        if let n = defaults.object(forKey: key) as? NSNumber {
            return n.int64Value
        }
        if let s = defaults.string(forKey: key), let parsed = Int64(s) {
            return parsed
        }
        return def
    }

    private func setInt64(_ key: String, _ value: Int64) {
        lock.lock()
        defaults.set(NSNumber(value: value), forKey: key)
        lock.unlock()
        notifyListeners()
    }

    private func bool(_ key: String, default def: Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let n = defaults.object(forKey: key) as? NSNumber {
            return n.boolValue
        }
        return def
    }

    private func setBool(_ key: String, _ value: Bool) {
        lock.lock()
        defaults.set(value, forKey: key)
        lock.unlock()
        notifyListeners()
    }

    private func float(_ key: String, default def: Float) -> Float {
        lock.lock()
        defer { lock.unlock() }
        if let n = defaults.object(forKey: key) as? NSNumber {
            return n.floatValue
        }
        if let s = defaults.string(forKey: key), let parsed = Float(s) {
            return parsed
        }
        return def
    }

    private func setFloat(_ key: String, _ value: Float) {
        lock.lock()
        defaults.set(NSNumber(value: value), forKey: key)
        lock.unlock()
        notifyListeners()
    }

    private func stringSet(_ key: String) -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        if let arr = defaults.stringArray(forKey: key) {
            return Set(arr)
        }
        return []
    }

    private func setStringSet(_ key: String, _ value: Set<String>) {
        lock.lock()
        defaults.set(Array(value), forKey: key)
        lock.unlock()
        notifyListeners()
    }

    private func removeKey(_ key: String) {
        lock.lock()
        defaults.removeObject(forKey: key)
        lock.unlock()
    }

    // MARK: - Step State Properties

    public var steps: Int {
        get { int("STEPS", default: 0) }
        set { setInt("STEPS", newValue) }
    }

    public var date: String {
        get {
            guard let raw = string("DATE"), !raw.isEmpty else { return "" }
            return raw
        }
        set { setString("DATE", newValue) }
    }

    public var isPaused: Bool {
        get { bool("is_paused", default: false) }
        set { setBool("is_paused", newValue) }
    }

    public var theme: String {
        get { string("theme") ?? "system" }
        set { setString("theme", newValue) }
    }

    public var height: Int {
        get { int("height", default: 180) }
        set { setString("height", "\(newValue)") }
    }

    public var weight: Float {
        get { float("weight", default: 70.0) }
        set { setString("weight", "\(newValue)") }
    }

    public var stepLength: Float {
        get {
            if let stored = defaults.object(forKey: "step_length") as? NSNumber {
                return stored.floatValue
            }
            if let s = string("step_length"), let parsed = Float(s) {
                return parsed
            }
            return StepFormatters.estimatedStepLengthCm(heightCm: height)
        }
        set { setFloat("step_length", newValue) }
    }

    public var stepLengthOverride: Float? {
        get {
            lock.lock()
            defer { lock.unlock() }
            if let n = defaults.object(forKey: "step_length") as? NSNumber {
                return n.floatValue
            }
            return nil
        }
        set {
            lock.lock()
            if let v = newValue {
                defaults.set(NSNumber(value: v), forKey: "step_length")
            } else {
                defaults.removeObject(forKey: "step_length")
            }
            lock.unlock()
            notifyListeners()
        }
    }

    public var unitSystem: UnitSystem {
        get { string("unit_system") == "imperial" ? .imperial : .metric }
        set { setString("unit_system", newValue.rawValue) }
    }

    public var dateFormatString: String {
        get { string("date_format") ?? "yyyy-MM-dd" }
        set { setString("date_format", newValue) }
    }

    public var firstDayOfWeek: Int {
        get {
            if let s = string("first_day_of_week"), let parsed = Int(s) {
                return parsed
            }
            return DayOfWeek.monday.calendarDay
        }
        set { setString("first_day_of_week", "\(newValue)") }
    }

    public var dayStartHour: Int {
        get { int("day_start_hour", default: 0) }
        set { setInt("day_start_hour", newValue) }
    }

    public var dayStartPrevHour: Int {
        get { int("day_start_prev_hour", default: 0) }
        set { setInt("day_start_prev_hour", newValue) }
    }

    public var dayStartSwitchMs: Int64 {
        get { int64("day_start_switch_ms", default: 0) }
        set { setInt64("day_start_switch_ms", newValue) }
    }

    public var dayStartRule: DayStartRule {
        lock.lock()
        defer { lock.unlock() }
        return currentDayStartRule
    }

    public func refreshDayStartRule() {
        let rule = DayStartRule(
            hour: int("day_start_hour", default: 0),
            prevHour: int("day_start_prev_hour", default: 0),
            switchMs: int64("day_start_switch_ms", default: 0)
        )
        lock.lock()
        currentDayStartRule = rule
        lock.unlock()
    }

    @discardableResult
    public func setDayStart(newHour: Int, nowMs: Int64, timeZone: TimeZone = .current) -> Int64 {
        guard StepFormatters.dayStartPresets.contains(newHour) else { return 0 }
        let curHour = dayStartHour
        let curPrev = dayStartPrevHour
        let curSwitch = dayStartSwitchMs
        let effective = nowMs >= curSwitch ? curHour : curPrev
        var writtenSwitchMs: Int64 = 0
        if newHour == effective {
            dayStartHour = newHour
            dayStartPrevHour = newHour
            dayStartSwitchMs = 0
        } else {
            guard let switchMs = StepFormatters.earliestSwitchMs(
                prevHour: effective,
                newHour: newHour,
                nowMs: nowMs,
                timeZone: timeZone
            ) else {
                return 0
            }
            dayStartHour = newHour
            dayStartPrevHour = effective
            dayStartSwitchMs = switchMs
            writtenSwitchMs = switchMs
        }
        refreshDayStartRule()
        return writtenSwitchMs
    }

    public var backupLocationUri: String? {
        get { string("backup_location_uri") }
        set { setString("backup_location_uri", newValue) }
    }

    public var backupFrequency: Int {
        get { int("backup_frequency", default: 0) }
        set { setString("backup_frequency", "\(newValue)") }
    }

    public var backupRetention: Int {
        get { int("backup_retention", default: 5) }
        set { setInt("backup_retention", newValue) }
    }

    public var dailyGoalNotification: Bool {
        get { bool("daily_goal_notification", default: false) }
        set { setBool("daily_goal_notification", newValue) }
    }

    public var dailyGoalTarget: Int {
        get { int("daily_goal_target", default: 10000) }
        set { setInt("daily_goal_target", newValue) }
    }

    public var dailyGoalNotificationProgressbar: Bool {
        get { bool("daily_goal_notification_progressbar", default: true) }
        set { setBool("daily_goal_notification_progressbar", newValue) }
    }

    public var liveNotification: Bool {
        get { bool("live_notification", default: false) }
        set { setBool("live_notification", newValue) }
    }

    public var encouragingNotifications: Bool {
        get { bool("encouraging_notifications", default: true) }
        set { setBool("encouraging_notifications", newValue) }
    }

    public var encouragingThresholds: Set<Int> {
        get {
            let raw = stringSet("encouraging_thresholds")
            let filtered = Set(raw.compactMap { Int($0) }.filter { (1...99).contains($0) })
            return filtered.isEmpty ? Self.defaultEncouragingThresholds : filtered
        }
        set {
            setStringSet("encouraging_thresholds", Set(newValue.map { "\($0)" }))
        }
    }

    public var encouragingState: String {
        get { string("encouraging_state") ?? "" }
        set { setString("encouraging_state", newValue) }
    }

    public var vehicleFilterEnabled: Bool {
        get { bool("vehicle_filter_enabled", default: true) }
        set { setBool("vehicle_filter_enabled", newValue) }
    }

    public var hourlyBreakdown: Bool {
        get { bool("hourly_breakdown", default: true) }
        set { setBool("hourly_breakdown", newValue) }
    }

    public var baseTotalSteps: Int64 {
        get { int64("base_total_steps", default: 0) }
        set { setInt64("base_total_steps", newValue) }
    }

    public var lastNotifiedMilestone: Int64 {
        get { int64("last_notified_milestone", default: 0) }
        set { setInt64("last_notified_milestone", newValue) }
    }

    public var milestoneNotificationsEnabled: Bool {
        get { bool("milestone_notifications_enabled", default: true) }
        set { setBool("milestone_notifications_enabled", newValue) }
    }

    public var lastSeenAnnouncementVersion: Int {
        get { int("last_seen_announcement_version", default: 0) }
        set { setInt("last_seen_announcement_version", newValue) }
    }

    public var starPromptHandled: Bool {
        get { bool("star_prompt_handled", default: false) }
        set { setBool("star_prompt_handled", newValue) }
    }

    public var lastPromptShownMs: Int64 {
        get { int64("last_prompt_shown_ms", default: 0) }
        set { setInt64("last_prompt_shown_ms", newValue) }
    }

    public var hintsSeen: Set<String> {
        get { stringSet("hints_seen") }
        set { setStringSet("hints_seen", newValue) }
    }

    public var hintsDisabled: Bool {
        get { bool("hints_disabled", default: false) }
        set { setBool("hints_disabled", newValue) }
    }

    public func markHintSeen(_ id: String) {
        var seen = hintsSeen
        seen.insert(id)
        hintsSeen = seen
    }

    public var onboardingCompleted: Bool {
        get { bool("onboarding_completed", default: true) }
        set { setBool("onboarding_completed", newValue) }
    }

    public var setupCardDismissed: Set<String> {
        get { stringSet("setup_card_dismissed") }
        set { setStringSet("setup_card_dismissed", newValue) }
    }

    // MARK: - Backup Settings Snapshot / Restore

    public func exportSettingsSnapshot() -> [ExportedSetting] {
        var out: [ExportedSetting] = []
        func addBool(_ key: String, _ v: Bool) {
            guard !Self.exportExcludedKeys.contains(key) else { return }
            out.append(ExportedSetting(key: key, type: "bool", value: .bool(v)))
        }
        func addInt(_ key: String, _ v: Int) {
            guard !Self.exportExcludedKeys.contains(key) else { return }
            out.append(ExportedSetting(key: key, type: "int", value: .int(v)))
        }
        func addLong(_ key: String, _ v: Int64) {
            guard !Self.exportExcludedKeys.contains(key) else { return }
            out.append(ExportedSetting(key: key, type: "long", value: .long(v)))
        }
        func addFloat(_ key: String, _ v: Float) {
            guard !Self.exportExcludedKeys.contains(key) else { return }
            out.append(ExportedSetting(key: key, type: "float", value: .float(Double(v))))
        }
        func addString(_ key: String, _ v: String) {
            guard !Self.exportExcludedKeys.contains(key) else { return }
            out.append(ExportedSetting(key: key, type: "string", value: .string(v)))
        }
        func addStringSet(_ key: String, _ v: Set<String>) {
            guard !Self.exportExcludedKeys.contains(key) else { return }
            out.append(ExportedSetting(key: key, type: "stringset", value: .stringSet(v.sorted())))
        }

        addString("theme", theme)
        addString("height", "\(height)")
        addString("weight", "\(weight)")
        addFloat("step_length", stepLength)
        addString("unit_system", unitSystem.rawValue)
        addString("date_format", dateFormatString)
        addString("first_day_of_week", "\(firstDayOfWeek)")
        addInt("day_start_hour", dayStartHour)
        addBool("vehicle_filter_enabled", vehicleFilterEnabled)
        addBool("hourly_breakdown", hourlyBreakdown)
        addBool("daily_goal_notification", dailyGoalNotification)
        addInt("daily_goal_target", dailyGoalTarget)
        addBool("daily_goal_notification_progressbar", dailyGoalNotificationProgressbar)
        addBool("live_notification", liveNotification)
        addBool("encouraging_notifications", encouragingNotifications)
        addStringSet("encouraging_thresholds", Set(encouragingThresholds.map { "\($0)" }))
        addBool("milestone_notifications_enabled", milestoneNotificationsEnabled)
        return out
    }

    public func restoreSettingsFromBackup(_ settings: [ExportedSetting]) {
        let clearableKeys = [
            "theme", "height", "weight", "step_length", "unit_system", "date_format",
            "first_day_of_week", "vehicle_filter_enabled", "hourly_breakdown",
            "backup_location_uri", "backup_frequency", "backup_retention",
            "daily_goal_notification", "daily_goal_target", "daily_goal_notification_progressbar",
            "live_notification", "encouraging_notifications", "encouraging_thresholds",
            "encouraging_state", "milestone_notifications_enabled",
            "star_prompt_handled", "last_prompt_shown_ms", "setup_card_dismissed",
            "day_start_prev_hour", "day_start_switch_ms",
        ]
        for key in clearableKeys {
            removeKey(key)
        }
        let validKeyRegex = try? NSRegularExpression(pattern: "^[A-Za-z0-9_]{1,64}$")
        for setting in settings {
            let key = setting.key
            let nsRange = NSRange(location: 0, length: key.utf16.count)
            guard let regex = validKeyRegex, regex.firstMatch(in: key, range: nsRange) != nil else { continue }
            guard !Self.exportExcludedKeys.contains(key) else { continue }
            if key == "day_start_hour" {
                guard setting.type == "int", let val = setting.value.intValue,
                      StepFormatters.dayStartPresets.contains(val) else {
                    continue
                }
                dayStartHour = val
                continue
            }
            switch setting.type {
            case "bool":
                if let b = setting.value.boolValue { setBool(key, b) }
            case "int":
                if let i = setting.value.intValue { setInt(key, i) }
            case "long":
                if let l = setting.value.longValue { setInt64(key, l) }
            case "float":
                if let d = setting.value.floatValue, d.isFinite { setFloat(key, Float(d)) }
            case "string":
                if let s = setting.value.stringValue { setString(key, s) }
            case "stringset":
                if case .stringSet(let arr) = setting.value { setStringSet(key, Set(arr)) }
            default:
                break
            }
        }
        refreshDayStartRule()
    }

    public static let allKnownKeys: Set<String> = [
        "STEPS", "DATE", "theme", "height", "weight", "step_length", "unit_system",
        "date_format", "first_day_of_week", "day_start_hour", "day_start_prev_hour",
        "day_start_switch_ms", "app_version_code", "vehicle_filter_enabled",
        "hourly_breakdown", "backup_location_uri", "backup_frequency", "backup_retention",
        "daily_goal_notification", "daily_goal_target", "daily_goal_notification_progressbar",
        "live_notification", "encouraging_notifications", "encouraging_thresholds",
        "encouraging_state", "base_total_steps", "last_notified_milestone",
        "milestone_notifications_enabled", "is_paused", "last_seen_announcement_version",
        "star_prompt_handled", "last_prompt_shown_ms", "hints_seen", "hints_disabled",
        "onboarding_completed", "setup_card_dismissed",
    ]
}
