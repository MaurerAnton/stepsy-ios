// SPDX-License-Identifier: GPL-3.0-only
// Notifications/TimedPauseManager.swift - Timed pause state and resume-until computation.

import Foundation

public final class TimedPauseManager {
    private let defaults: UserDefaults
    private let keyPauseEndTime = "pause_end_time"
    private let keyOriginalDuration = "original_pause_duration"
    private let nowMsProvider: () -> Int64

    public init(
        suiteName: String = "com.maureranton.stepsy.timed_pause",
        nowMsProvider: @escaping () -> Int64 = { StepFormatters.currentMillis() }
    ) {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
        self.nowMsProvider = nowMsProvider
    }

    public func setPauseEndTime(endTimeMillis: Int64, durationMinutes: Int) {
        defaults.set(NSNumber(value: endTimeMillis), forKey: keyPauseEndTime)
        defaults.set(durationMinutes, forKey: keyOriginalDuration)
    }

    public func getPauseEndTime() -> Int64 {
        (defaults.object(forKey: keyPauseEndTime) as? NSNumber)?.int64Value ?? 0
    }

    public func originalPauseDurationMinutes() -> Int {
        defaults.integer(forKey: keyOriginalDuration)
    }

    public func clearPauseEndTime() {
        defaults.removeObject(forKey: keyPauseEndTime)
        defaults.removeObject(forKey: keyOriginalDuration)
    }

    public func isTimedPauseActive() -> Bool {
        let end = getPauseEndTime()
        return end > 0 && nowMsProvider() < end
    }

    public func shouldResumeCounting() -> Bool {
        let end = getPauseEndTime()
        return end > 0 && nowMsProvider() >= end
    }

    public func remainingTimeText(use24Hour: Bool = true) -> String? {
        let end = getPauseEndTime()
        let now = nowMsProvider()
        if end <= 0 || now >= end { return nil }
        let endDate = Date(timeIntervalSince1970: Double(end) / 1000.0)
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = use24Hour ? "HH:mm" : "h:mm a"
        let formatted = df.string(from: endDate)
        return "Step counting paused until \(formatted)"
    }

    /// Computes resume timestamp for a chosen wall-clock hour/minute, rolling over to next day if needed.
    public static func computeResumeTimestampMs(
        hour: Int,
        minute: Int,
        nowMs: Int64,
        timeZone: TimeZone = .current
    ) -> (endTimeMs: Int64, durationMinutes: Int) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let nowDate = Date(timeIntervalSince1970: Double(nowMs) / 1000.0)
        var comps = cal.dateComponents([.year, .month, .day], from: nowDate)
        comps.hour = max(0, min(23, hour))
        comps.minute = max(0, min(59, minute))
        comps.second = 0
        var resumeDate = cal.date(from: comps) ?? nowDate
        if resumeDate < nowDate {
            resumeDate = cal.date(byAdding: .day, value: 1, to: resumeDate) ?? resumeDate.addingTimeInterval(86400)
        }
        let endMs = Int64(resumeDate.timeIntervalSince1970 * 1000.0)
        let diffMs = endMs - nowMs
        let durationMinutes = max(1, Int((diffMs + 59_999) / 60_000))
        return (endMs, durationMinutes)
    }

    public func scheduleForMinutes(_ minutes: Int, nowMs: Int64? = nil) -> Int64 {
        let base = nowMs ?? nowMsProvider()
        let end = base + Int64(minutes) * 60_000
        setPauseEndTime(endTimeMillis: end, durationMinutes: minutes)
        return end
    }

    public func scheduleUntil(hour: Int, minute: Int, nowMs: Int64? = nil, timeZone: TimeZone = .current) -> Int64 {
        let base = nowMs ?? nowMsProvider()
        let computed = Self.computeResumeTimestampMs(hour: hour, minute: minute, nowMs: base, timeZone: timeZone)
        setPauseEndTime(endTimeMillis: computed.endTimeMs, durationMinutes: computed.durationMinutes)
        return computed.endTimeMs
    }
}
