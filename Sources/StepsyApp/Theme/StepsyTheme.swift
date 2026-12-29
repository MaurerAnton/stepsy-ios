// SPDX-License-Identifier: GPL-3.0-only
// Theme/StepsyTheme.swift - Light/Dark palette, color tokens, typography, and theme selection.

import SwiftUI
import UIKit
import StepsyCore

public struct StepsyPalette {
    public let accent: Color
    public let primary: Color
    public let onPrimary: Color
    public let surface: Color
    public let onSurface: Color
    public let background: Color
    public let dialogSurface: Color
    public let muted: Color
    public let special: Color
    public let goal: Color
    public let silver: Color
    public let flame: Color
    public let distance: Color
    public let stepsDay: Color
    public let lap2: Color
    public let lap3: Color
    public let lap4: Color
    public let lap5: Color
    public let lapPeak: Color
    public let lapSheen: Color

    public static let light = StepsyPalette(
        accent: Color(hex: 0x575757),
        primary: Color(hex: 0x282828),
        onPrimary: Color(hex: 0xFFFFFF),
        surface: Color(hex: 0xFFFFFF),
        onSurface: Color(hex: 0x121212),
        background: Color(hex: 0xFFFFFF),
        dialogSurface: Color(hex: 0xF4F4F4),
        muted: Color(hex: 0x575757).opacity(0x12 / 255.0),
        special: Color(hex: 0xCB2B66),
        goal: Color(hex: 0x5A5A5A),
        silver: Color(hex: 0x6F6F6F),
        flame: Color(hex: 0xE65100),
        distance: Color(hex: 0x4A6F92),
        stepsDay: Color(hex: 0x5E7F54),
        lap2: Color(hex: 0x757575),
        lap3: Color(hex: 0x8F8F8F),
        lap4: Color(hex: 0xAAAAAA),
        lap5: Color(hex: 0xC4C4C4),
        lapPeak: Color(hex: 0xCCCCCC),
        lapSheen: Color(hex: 0xF5F5F5)
    )

    public static let dark = StepsyPalette(
        accent: Color(hex: 0x999999),
        primary: Color(hex: 0x333333),
        onPrimary: Color(hex: 0xE9E9E9),
        surface: Color(hex: 0x000000),
        onSurface: Color(hex: 0xF0F0F0),
        background: Color(hex: 0x000000),
        dialogSurface: Color(hex: 0x090909),
        muted: Color(hex: 0x999999).opacity(0x12 / 255.0),
        special: Color(hex: 0xFFD54F),
        goal: Color(hex: 0x8F8F8F),
        silver: Color(hex: 0xD6D6D6),
        flame: Color(hex: 0xFF7043),
        distance: Color(hex: 0x8FB4D9),
        stepsDay: Color(hex: 0x9CC596),
        lap2: Color(hex: 0xA6A6A6),
        lap3: Color(hex: 0xBEBEBE),
        lap4: Color(hex: 0xD4D4D4),
        lap5: Color(hex: 0xE6E6E6),
        lapPeak: Color(hex: 0xFFFFFF),
        lapSheen: Color(hex: 0xFFFFFF)
    )

    public var lapPalette: [Color] {
        [goal, goal, lap2, lap3, lap4, lap5, lap5, lapPeak, lapPeak, lapPeak]
    }

    public func lapColor(forLap lap: Int) -> Color {
        let pal = lapPalette
        let idx = max(0, min(pal.count - 1, lap))
        return pal[idx]
    }

    public func washGradient(forLap lap: Int, dark: Bool) -> LinearGradient {
        let crown = dark ? [0.40, 0.55] : [0.30, 0.44]
        let sink = dark ? [0.22, 0.32] : [0.55, 0.72]
        let phase = lap <= 1 ? 0 : 1
        let top = blend(goal, toward: .white, fraction: crown[phase])
        let bottom = blend(goal, toward: .black, fraction: sink[phase])
        return LinearGradient(colors: [top, goal, bottom], startPoint: .top, endPoint: .bottom)
    }

    private func blend(_ base: Color, toward target: Color, fraction: Double) -> Color {
        let f = max(0, min(1, fraction))
        return Color(
            red: base.redComponent * (1 - f) + target.redComponent * f,
            green: base.greenComponent * (1 - f) + target.greenComponent * f,
            blue: base.blueComponent * (1 - f) + target.blueComponent * f
        )
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }

    var redComponent: Double {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Double(r)
    }

    var greenComponent: Double {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Double(g)
    }

    var blueComponent: Double {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Double(b)
    }
}

public enum StepsyTypography {
    public static func hero(_ size: CGFloat = 56) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }

    public static func count(_ size: CGFloat = 48) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }

    public static func mediumCount(_ size: CGFloat = 20) -> Font {
        .system(size: size, weight: .semibold, design: .rounded).monospacedDigit()
    }
}

public struct StepsyThemePaletteKey: EnvironmentKey {
    public static let defaultValue: StepsyPalette = .light
}

public extension EnvironmentValues {
    var stepsyPalette: StepsyPalette {
        get { self[StepsyThemePaletteKey.self] }
        set { self[StepsyThemePaletteKey.self] = newValue }
    }
}

public struct StepsyThemeModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    public func body(content: Content) -> some View {
        let palette = colorScheme == .dark ? StepsyPalette.dark : StepsyPalette.light
        content
            .environment(\.stepsyPalette, palette)
            .background(palette.background.ignoresSafeArea())
            .foregroundColor(palette.onSurface)
    }
}

public extension View {
    func applyStepsyTheme() -> some View {
        modifier(StepsyThemeModifier())
    }
}
