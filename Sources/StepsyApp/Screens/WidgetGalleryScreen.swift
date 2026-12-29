// SPDX-License-Identifier: GPL-3.0-only
// Screens/WidgetGalleryScreen.swift - Interactive previews and configurators for Icon, Compact, Plain, and Ring widgets.

import SwiftUI
import StepsyCore

public struct WidgetGalleryScreen: View {
    @Environment(\.stepsyPalette) private var palette
    @EnvironmentObject private var envRef: AppEnvironmentReference
    public let onBack: () -> Void

    @State private var selectedType: WidgetConfigType = .ring
    @State private var previewSteps = 6240
    @State private var textScale: Double = 100
    @State private var opacity: Double = 100
    @State private var themeMode: WidgetThemeMode = .system
    @State private var stepFormat: WidgetStepCountFormat = .delimited
    @State private var showSteps = true
    @State private var showDistance = true
    @State private var showPercent = true
    @State private var reachedColor: WidgetReachedColor = .default

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    private var goal: Int {
        envRef.env.preferences.dailyGoalTarget
    }

    private var currentValues: WidgetConfigValues {
        WidgetConfigValues(
            opacity: Int(opacity),
            useDynamicColors: false,
            textScale: Int(textScale),
            themeMode: themeMode,
            stepCountFormat: stepFormat,
            showSteps: showSteps,
            showDistance: showDistance,
            showPercent: showPercent,
            reachedColor: reachedColor
        )
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScreenHeaderView(title: "Widgets Preview", onBack: onBack)

            ScrollView {
                VStack(spacing: 18) {
                    PillSelectorView(
                        options: WidgetConfigType.allCases.map { (value: $0, label: $0.displayName) },
                        selected: selectedType,
                        onSelect: { t in
                            selectedType = t
                            stepFormat = t.defaultStepCountFormat
                        }
                    )

                    widgetPreviewStage

                    SettingGroupView {
                        SettingRowView(
                            title: "Shuffle preview",
                            summary: "Cycle sample step totals",
                            systemIcon: "shuffle",
                            action: {
                                let candidates = [1240, 4320, 6240, 8500, 10000, 12480, 15320]
                                previewSteps = candidates.randomElement() ?? 6240
                            }
                        )
                        SettingDividerView()
                        SettingRowView(title: "Step count format", systemIcon: "textformat.123", showChevron: false, action: nil)
                        PillSelectorView(
                            options: [
                                (value: WidgetStepCountFormat.plain, label: "Plain"),
                                (value: WidgetStepCountFormat.delimited, label: "Formatted"),
                                (value: WidgetStepCountFormat.short, label: "Shortened"),
                            ],
                            selected: stepFormat,
                            onSelect: { stepFormat = $0 }
                        )
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)

                        SettingDividerView()
                        SettingRowView(title: "Theme mode", systemIcon: "paintbrush", showChevron: false, action: nil)
                        PillSelectorView(
                            options: WidgetThemeMode.allCases.map { (value: $0, label: $0.rawValue.capitalized) },
                            selected: themeMode,
                            onSelect: { themeMode = $0 }
                        )
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)

                        SettingDividerView()
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Content Scale: \(Int(textScale))%")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(palette.onSurface)
                            Slider(value: $textScale, in: 75...150, step: 5)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)

                        SettingDividerView()
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Background Opacity: \(Int(opacity))%")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(palette.onSurface)
                            Slider(value: $opacity, in: 20...100, step: 10)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)

                        SettingDividerView()
                        Toggle("Steps", isOn: $showSteps)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                        Toggle("Distance", isOn: $showDistance)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                        Toggle("Percentage", isOn: $showPercent)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 6)
                    }

                    Spacer().frame(height: 24)
                }
                .padding(.horizontal, 16)
            }
        }
        .background(palette.background.ignoresSafeArea())
    }

    private var widgetPreviewStage: some View {
        let payload = WidgetRenderCalculator.computePayload(
            type: selectedType,
            steps: previewSteps,
            goal: goal,
            values: currentValues,
            stepLengthCm: envRef.env.preferences.stepLength,
            unitSystem: envRef.env.preferences.unitSystem
        )
        let scale = CGFloat(textScale / 100.0)
        return ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(palette.muted)
                .frame(height: 200)

            VStack(spacing: 8) {
                switch selectedType {
                case .ring:
                    ZStack {
                        Circle()
                            .stroke(palette.accent.opacity(0.3), lineWidth: 9)
                            .frame(width: 102, height: 102)
                        Circle()
                            .trim(from: 0, to: CGFloat(max(0.02, min(1.0, payload.progress))))
                            .stroke(palette.special, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .frame(width: 102, height: 102)
                        VStack(spacing: 2) {
                            if showSteps {
                                Text(payload.stepsText)
                                    .font(.system(size: 20 * scale, weight: .bold, design: .rounded))
                                    .foregroundColor(palette.onSurface)
                            }
                            if showPercent {
                                Text(payload.percentText)
                                    .font(.system(size: 11 * scale, weight: .medium))
                                    .foregroundColor(palette.accent)
                            }
                        }
                    }
                case .compact:
                    VStack(spacing: 3) {
                        Text(payload.stepsText)
                            .font(.system(size: 24 * scale, weight: .bold, design: .rounded))
                            .foregroundColor(palette.onSurface)
                        Text(payload.distanceText)
                            .font(.system(size: 14 * scale, weight: .medium))
                            .foregroundColor(palette.accent)
                    }
                case .plain:
                    Text(StepFormatters.stepsFormatted(previewSteps))
                        .font(.system(size: 22 * scale, weight: .regular, design: .rounded))
                        .foregroundColor(palette.onSurface)
                case .icon:
                    HStack(spacing: 12) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 32 * scale, weight: .semibold))
                            .foregroundColor(palette.onSurface)
                        VStack(alignment: .leading, spacing: 2) {
                            if showSteps {
                                Text(payload.stepsText)
                                    .font(.system(size: 24 * scale, weight: .bold, design: .rounded))
                                    .foregroundColor(palette.onSurface)
                            }
                            if showDistance {
                                Text(payload.distanceText)
                                    .font(.system(size: 14 * scale, weight: .medium))
                                    .foregroundColor(palette.accent)
                            }
                        }
                    }
                }
            }
        }
    }
}
