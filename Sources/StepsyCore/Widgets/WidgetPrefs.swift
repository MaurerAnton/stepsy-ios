// SPDX-License-Identifier: GPL-3.0-only
// Widgets/WidgetPrefs.swift - Per-widget configuration persistence and shared widget render state.

import Foundation

public final class WidgetPrefsStore {
    private let defaults: UserDefaults
    private let widgetId: Int

    public init(widgetId: Int, suiteName: String? = nil) {
        self.widgetId = widgetId
        let resolvedSuite = suiteName ?? "com.maureranton.stepsy.widget_prefs_\(widgetId)"
        self.defaults = UserDefaults(suiteName: resolvedSuite) ?? .standard
    }

    public func load(defaultStepCountFormat: WidgetStepCountFormat = .plain) -> WidgetConfigValues {
        let opacity = defaults.object(forKey: "opacity") as? Int ?? 100
        let dynamic = defaults.bool(forKey: "use_dynamic_colors")
        let textScale = defaults.object(forKey: "text_scale") as? Int ?? 100
        let themeMode = WidgetThemeMode(rawValue: defaults.string(forKey: "theme_mode") ?? "") ?? .system
        let formatRaw = defaults.string(forKey: "step_count_format")
        let stepCountFormat: WidgetStepCountFormat
        if let raw = formatRaw, let found = WidgetStepCountFormat(rawValue: raw) {
            stepCountFormat = found
        } else {
            stepCountFormat = defaultStepCountFormat
        }
        let showSteps = defaults.object(forKey: "show_steps") as? Bool ?? true
        let showDistance = defaults.object(forKey: "show_distance") as? Bool ?? true
        let showPercent = defaults.object(forKey: "show_percent") as? Bool ?? true
        let reachedColor = WidgetReachedColor(rawValue: defaults.string(forKey: "reached_color") ?? "") ?? .default
        return WidgetConfigValues(
            opacity: opacity,
            useDynamicColors: dynamic,
            textScale: textScale,
            themeMode: themeMode,
            stepCountFormat: stepCountFormat,
            showSteps: showSteps,
            showDistance: showDistance,
            showPercent: showPercent,
            reachedColor: reachedColor
        )
    }

    public func save(_ values: WidgetConfigValues) {
        defaults.set(values.opacity, forKey: "opacity")
        defaults.set(values.useDynamicColors, forKey: "use_dynamic_colors")
        defaults.set(values.textScale, forKey: "text_scale")
        defaults.set(values.themeMode.rawValue, forKey: "theme_mode")
        defaults.set(values.stepCountFormat.rawValue, forKey: "step_count_format")
        defaults.set(values.showSteps, forKey: "show_steps")
        defaults.set(values.showDistance, forKey: "show_distance")
        defaults.set(values.showPercent, forKey: "show_percent")
        defaults.set(values.reachedColor.rawValue, forKey: "reached_color")
    }
}

public struct WidgetRenderPayload: Equatable, Sendable {
    public let type: WidgetConfigType
    public let steps: Int
    public let stepsText: String
    public let distanceText: String
    public let percentText: String
    public let progress: Float
    public let goalReached: Bool
    public let ringProgressStep: Int
    public let palette: WidgetPalette
}

public enum WidgetRenderCalculator {
    public static let ringProgressSteps = 200
    public static let ringBaseDp: Float = 96.0
    public static let ringStrokeDp: Float = 9.0

    public static func computePayload(
        type: WidgetConfigType,
        steps: Int,
        goal: Int,
        values: WidgetConfigValues,
        stepLengthCm: Float,
        unitSystem: UnitSystem
    ) -> WidgetRenderPayload {
        let hasGoal = goal > 0
        let progress = hasGoal ? Float(steps) / Float(goal) : 0.0
        let reached = hasGoal && progress >= 1.0
        let stepText = values.stepCountFormat.format(steps: steps)
        let distanceText = StepFormatters.distanceDisplay(steps: steps, stepLengthCm: stepLengthCm, system: unitSystem)
        let percentText: String
        if hasGoal {
            percentText = "\(Int(progress * 100.0))%"
        } else {
            percentText = distanceText
        }
        let ringStep = Int(max(0, min(1, progress)) * Float(ringProgressSteps))
        let palette = WidgetPalette.resolve(
            mode: values.themeMode,
            useDynamicColors: values.useDynamicColors,
            opacityPercent: Float(values.opacity)
        )
        return WidgetRenderPayload(
            type: type,
            steps: steps,
            stepsText: stepText,
            distanceText: distanceText,
            percentText: percentText,
            progress: progress,
            goalReached: reached,
            ringProgressStep: ringStep,
            palette: palette
        )
    }
}

public final class WidgetUpdateCoordinator {
    private let lock = NSLock()
    private var lastSteps: Int?
    private var lastGoal: Int?
    public private(set) var updateCount: Int = 0

    public init() {}

    @discardableResult
    public func updateIfNeeded(steps: Int, goal: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if lastSteps == steps && lastGoal == goal {
            return false
        }
        lastSteps = steps
        lastGoal = goal
        updateCount += 1
        return true
    }

    public func resetCache() {
        lock.lock()
        lastSteps = nil
        lastGoal = nil
        lock.unlock()
    }
}
