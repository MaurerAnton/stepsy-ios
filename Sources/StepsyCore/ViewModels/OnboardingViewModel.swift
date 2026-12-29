// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/OnboardingViewModel.swift - Onboarding flow sequencing, restore states, and setup gap evaluation.

import Foundation
import Combine

public enum OnboardingStep: String, CaseIterable, Sendable {
    case welcome
    case steps
    case pocket
    case body
    case goal

    public var eyebrow: String {
        switch self {
        case .welcome: return "Step counter"
        case .steps: return "Physical Activity"
        case .pocket: return "Battery"
        case .body: return "About you"
        case .goal: return "Daily goal"
        }
    }
}

public enum SetupGap: String, CaseIterable, Sendable {
    case activity
    case battery
    case notifications

    public var title: String {
        switch self {
        case .activity: return "Grant access to activity"
        case .battery: return "Stability in the background"
        case .notifications: return "Notifications"
        }
    }

    public var summary: String {
        switch self {
        case .activity: return "This permission is required to make use of your phone's step detection sensor."
        case .battery: return "Stepsy is lightweight by design, but your system may prevent it from counting steps reliably. Allow the app to work in the background."
        case .notifications: return "Optional progress in live notification, encouraging reminders as you come near the step goal and more. Recommended."
        }
    }
}

@MainActor
public final class OnboardingViewModel: ObservableObject {
    private let env: AppEnvironment

    @Published public var sequence: [OnboardingStep] = [.welcome, .steps, .pocket, .body, .goal]
    @Published public var stepIndex: Int = 0
    @Published public var steps: Int = 0
    @Published public var canTrack: Bool = true
    @Published public var batteryExempt: Bool = false
    @Published public var notificationsOn: Bool = true
    @Published public var restoreState: Int = 0
    @Published public var restoredRows: Int = 0
    @Published public var pendingImportData: Data?
    @Published public var toastMessage: String?
    @Published public var finished: Bool = false

    public static let restoreIdle = 0
    public static let restoreDone = 1
    public static let restoreInvalid = 2
    public static let restoreFailed = 3

    public init(env: AppEnvironment) {
        self.env = env
        let hasSensor = env.pedometer.isStepCountingAvailable
        var seq: [OnboardingStep] = [.welcome]
        if hasSensor {
            seq.append(.steps)
            seq.append(.pocket)
        }
        seq.append(.body)
        seq.append(.goal)
        self.sequence = seq
        self.canTrack = hasSensor && env.pedometer.authorizationStatus == .authorized
        self.batteryExempt = env.isSimulatorMode
        self.notificationsOn = true
    }

    public var currentStep: OnboardingStep {
        let idx = max(0, min(sequence.count - 1, stepIndex))
        return sequence[idx]
    }

    public var canGoBack: Bool {
        stepIndex > 0
    }

    public func next() {
        if stepIndex >= sequence.count - 1 {
            finish()
        } else {
            stepIndex += 1
        }
    }

    public func back() {
        if stepIndex > 0 { stepIndex -= 1 }
    }

    public func finish() {
        env.preferences.onboardingCompleted = true
        finished = true
    }

    public func requestStepAuthorization() {
        env.pedometer.requestAuthorization { [weak self] status in
            guard let self = self else { return }
            self.canTrack = (status == .authorized)
            self.env.preferences.refreshDayStartRule()
        }
    }

    public func handleRestoreData(_ data: Data) {
        let format = env.backupImport.detectFormat(data: data)
        if format == .invalid {
            restoreState = Self.restoreInvalid
            return
        }
        if format == .unsupported {
            toastMessage = "This backup was created using a newer version of Stepsy. Update the app and try again."
            return
        }
        if env.backupImport.hasHistory() {
            pendingImportData = data
        } else {
            performRestore(data: data)
        }
    }

    public func confirmPendingRestore() {
        guard let data = pendingImportData else { return }
        pendingImportData = nil
        performRestore(data: data)
    }

    private func performRestore(data: Data) {
        let outcome = env.backupImport.importAndReplace(data: data)
        switch outcome {
        case .imported(let rows, _, _):
            restoredRows = rows
            restoreState = Self.restoreDone
            steps = env.preferences.steps
            env.reportDataStore.invalidate()
        case .failed:
            restoreState = Self.restoreFailed
        case .unsupported:
            toastMessage = "This backup was created using a newer version of Stepsy. Update the app and try again."
        }
    }

    public func setBodyPreferences(heightCm: Int, weightKg: Float, goal: Int) {
        env.preferences.height = heightCm
        env.preferences.weight = weightKg
        env.preferences.dailyGoalTarget = goal
    }

    public func missingSetupGaps() -> [SetupGap] {
        let dismissed = env.preferences.setupCardDismissed
        var gaps: [SetupGap] = []
        if env.pedometer.isStepCountingAvailable && env.pedometer.authorizationStatus != .authorized {
            gaps.append(.activity)
        }
        if !batteryExempt && !dismissed.contains(SetupGap.battery.rawValue) {
            gaps.append(.battery)
        }
        if !notificationsOn && !dismissed.contains(SetupGap.notifications.rawValue) {
            gaps.append(.notifications)
        }
        return gaps
    }

    public func dismissGap(_ gap: SetupGap) {
        var s = env.preferences.setupCardDismissed
        s.insert(gap.rawValue)
        env.preferences.setupCardDismissed = s
    }
}
