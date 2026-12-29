// SPDX-License-Identifier: GPL-3.0-only
// Models/WidgetModels.swift - Widget species configuration and palette models.

import Foundation

public enum WidgetConfigType: String, Codable, CaseIterable, Sendable {
    case icon
    case compact
    case plain
    case ring

    public var displayName: String {
        switch self {
        case .icon: return "Steps/Distance"
        case .compact: return "Compact"
        case .plain: return "Plain"
        case .ring: return "Ring"
        }
    }

    public var stepsBaseSp: Float {
        switch self {
        case .icon: return 24.0
        case .compact: return 24.0
        case .plain: return 22.0
        case .ring: return 20.0
        }
    }

    public var distanceBaseSp: Float? {
        switch self {
        case .icon: return 14.0
        case .compact: return 14.0
        case .plain: return nil
        case .ring: return 11.0
        }
    }

    public var stepsBold: Bool {
        switch self {
        case .icon, .compact, .ring: return true
        case .plain: return false
        }
    }

    public var textScaleFrom: Float {
        switch self {
        case .icon, .compact, .ring: return 75.0
        case .plain: return 65.0
        }
    }

    public var textScaleTo: Float {
        switch self {
        case .icon: return 175.0
        case .compact, .ring: return 150.0
        case .plain: return 165.0
        }
    }

    public var iconBaseWidthDp: Float? {
        self == .icon ? 34.0 : nil
    }

    public var iconBaseHeightDp: Float? {
        self == .icon ? 44.0 : nil
    }

    public var defaultStepCountFormat: WidgetStepCountFormat {
        switch self {
        case .icon: return .plain
        case .compact: return .delimited
        case .plain: return .plain
        case .ring: return .delimited
        }
    }

    public static let textScaleStep: Float = 5.0
}

public enum WidgetThemeMode: String, Codable, CaseIterable, Sendable {
    case system
    case light
    case dark
}

public enum WidgetStepCountFormat: String, Codable, CaseIterable, Sendable {
    case plain
    case delimited
    case short

    public func format(steps: Int) -> String {
        switch self {
        case .plain:
            return "\(steps)"
        case .delimited:
            return StepFormatters.formatSteps(steps)
        case .short:
            return StepFormatters.formatShortStepsDecimal(Int64(steps))
        }
    }
}

public enum WidgetReachedColor: String, Codable, CaseIterable, Sendable {
    case `default`
    case green
    case red
    case blue
    case orange
    case pink

    public var displayName: String {
        switch self {
        case .default: return "Default"
        case .green: return "Green"
        case .red: return "Red"
        case .blue: return "Blue"
        case .orange: return "Orange"
        case .pink: return "Pink"
        }
    }
}

public struct WidgetConfigValues: Codable, Equatable, Sendable {
    public var opacity: Int
    public var useDynamicColors: Bool
    public var textScale: Int
    public var themeMode: WidgetThemeMode
    public var stepCountFormat: WidgetStepCountFormat
    public var showSteps: Bool
    public var showDistance: Bool
    public var showPercent: Bool
    public var reachedColor: WidgetReachedColor

    public init(
        opacity: Int = 100,
        useDynamicColors: Bool = false,
        textScale: Int = 100,
        themeMode: WidgetThemeMode = .system,
        stepCountFormat: WidgetStepCountFormat = .plain,
        showSteps: Bool = true,
        showDistance: Bool = true,
        showPercent: Bool = true,
        reachedColor: WidgetReachedColor = .default
    ) {
        self.opacity = opacity
        self.useDynamicColors = useDynamicColors
        self.textScale = textScale
        self.themeMode = themeMode
        self.stepCountFormat = stepCountFormat
        self.showSteps = showSteps
        self.showDistance = showDistance
        self.showPercent = showPercent
        self.reachedColor = reachedColor
    }
}

public struct WidgetPalette: Codable, Equatable, Sendable {
    public let primaryHex: String
    public let secondaryHex: String
    public let backgroundHex: String
    public let backgroundAlpha: Double

    public init(primaryHex: String, secondaryHex: String, backgroundHex: String, backgroundAlpha: Double) {
        self.primaryHex = primaryHex
        self.secondaryHex = secondaryHex
        self.backgroundHex = backgroundHex
        self.backgroundAlpha = backgroundAlpha
    }

    public static func resolve(mode: WidgetThemeMode, useDynamicColors: Bool, opacityPercent: Float) -> WidgetPalette {
        let alpha = Double(max(0, min(100, opacityPercent))) / 100.0
        switch mode {
        case .dark:
            return WidgetPalette(
                primaryHex: useDynamicColors ? "#E9E9E9" : "#E9E9E9",
                secondaryHex: useDynamicColors ? "#BCBCBC" : "#BCBCBC",
                backgroundHex: "#000000",
                backgroundAlpha: alpha * (useDynamicColors ? 1.0 : 0.50)
            )
        case .light, .system:
            return WidgetPalette(
                primaryHex: useDynamicColors ? "#161616" : "#161616",
                secondaryHex: useDynamicColors ? "#292929" : "#292929",
                backgroundHex: "#FFFFFF",
                backgroundAlpha: alpha * (useDynamicColors ? 1.0 : 0.50)
            )
        }
    }
}
