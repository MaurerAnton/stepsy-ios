// SPDX-License-Identifier: GPL-3.0-only
// Notifications/AnnouncementManager.swift - Onboarding hint gating, announcements, and star prompt logic.

import Foundation

public struct StepsyAnnouncement: Equatable, Sendable {
    public let id: Int
    public let title: String
    public let body: String
    public let badge: String
    public let swipeDismiss: Bool

    public init(id: Int, title: String, body: String, badge: String, swipeDismiss: Bool) {
        self.id = id
        self.title = title
        self.body = body
        self.badge = badge
        self.swipeDismiss = swipeDismiss
    }
}

public final class AnnouncementManager {
    public static let starMinAgeMs: Int64 = 14 * 24 * 60 * 60 * 1000
    public static let starQuietMs: Int64 = 7 * 24 * 60 * 60 * 1000

    public static let currentAnnouncement: StepsyAnnouncement = StepsyAnnouncement(
        id: 24,
        title: "Stepsy iOS Native Port",
        body: "Stepsy now runs natively on iOS with CoreMotion step tracking, offline SQLite history, hourly charts, reports, achievements, widgets previews, and full JSON/CSV backup & restore. Everything stays on your device.",
        badge: "🎉",
        swipeDismiss: false
    )

    private let preferences: AppPreferences
    private let nowMsProvider: () -> Int64
    private let firstInstallMs: Int64

    public init(
        preferences: AppPreferences,
        firstInstallMs: Int64,
        nowMsProvider: @escaping () -> Int64 = { StepFormatters.currentMillis() }
    ) {
        self.preferences = preferences
        self.firstInstallMs = firstInstallMs
        self.nowMsProvider = nowMsProvider
    }

    public func pendingKind() -> AnnouncementKind? {
        if hasPendingAnnouncement() { return .announcement }
        if shouldShowStarPrompt() { return .star }
        return nil
    }

    public func hasPendingAnnouncement() -> Bool {
        Self.currentAnnouncement.id > preferences.lastSeenAnnouncementVersion
    }

    public func shouldShowStarPrompt() -> Bool {
        if preferences.starPromptHandled { return false }
        let now = nowMsProvider()
        let quietSince = max(firstInstallMs, preferences.lastPromptShownMs)
        return (now - firstInstallMs >= Self.starMinAgeMs) &&
               (now - quietSince >= Self.starQuietMs)
    }

    public func markHandled(_ kind: AnnouncementKind) {
        preferences.lastPromptShownMs = nowMsProvider()
        switch kind {
        case .announcement:
            preferences.lastSeenAnnouncementVersion = Self.currentAnnouncement.id
        case .star:
            preferences.starPromptHandled = true
        }
    }
}

public final class HintManager {
    public static let heroSwipe = HintKind.heroSwipe.rawValue
    public static let calendarMonth = HintKind.calendarMonth.rawValue
    public static let stepCount = HintKind.stepCount.rawValue
    public static let heroSwipeMinAgeMs: Int64 = 7 * 24 * 60 * 60 * 1000

    private let preferences: AppPreferences
    private let nowMsProvider: () -> Int64
    private let firstInstallMs: Int64

    public init(
        preferences: AppPreferences,
        firstInstallMs: Int64 = 0,
        nowMsProvider: @escaping () -> Int64 = { StepFormatters.currentMillis() }
    ) {
        self.preferences = preferences
        self.firstInstallMs = firstInstallMs
        self.nowMsProvider = nowMsProvider
    }

    public func shouldShow(
        id: String,
        seen: Set<String>? = nil,
        disabled: Bool? = nil,
        minInstallAgeMs: Int64 = 0
    ) -> Bool {
        let effectiveSeen = seen ?? preferences.hintsSeen
        let effectiveDisabled = disabled ?? preferences.hintsDisabled
        if effectiveDisabled || effectiveSeen.contains(id) { return false }
        if minInstallAgeMs <= 0 { return true }
        return (nowMsProvider() - firstInstallMs) >= minInstallAgeMs
    }

    public func markSeen(_ id: String) {
        preferences.markHintSeen(id)
    }

    public func hideAll() {
        preferences.hintsDisabled = true
    }

    public func restoreHints() {
        preferences.hintsSeen = []
        preferences.hintsDisabled = false
    }
}
