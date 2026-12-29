// SPDX-License-Identifier: GPL-3.0-only
// Screens/OnboardingScreen.swift - Multi-step first-run flow: welcome, steps access, battery, body metrics, goal.

import SwiftUI
import StepsyCore

public struct OnboardingScreen: View {
    @ObservedObject public var vm: OnboardingViewModel
    @Environment(\.stepsyPalette) private var palette
    @EnvironmentObject private var envRef: AppEnvironmentReference
    public let onFinished: () -> Void

    @State private var bodyHeightText = "180"
    @State private var bodyWeightText = "70"
    @State private var goalPreset = 10000

    public init(vm: OnboardingViewModel, onFinished: @escaping () -> Void) {
        self.vm = vm
        self.onFinished = onFinished
    }

    public var body: some View {
        VStack(spacing: 0) {
            // Top navigation row
            HStack {
                if vm.canGoBack {
                    Button {
                        vm.back()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 40, height: 40)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Button {
                    vm.finish()
                    onFinished()
                } label: {
                    Text("SKIP SETUP")
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(1.6)
                        .foregroundColor(palette.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("onboarding_skip_button")
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            // Progress dots
            HStack(spacing: 8) {
                ForEach(Array(vm.sequence.enumerated()), id: \.offset) { idx, _ in
                    Capsule()
                        .fill(idx == vm.stepIndex ? palette.onSurface : palette.onSurface.opacity(0.2))
                        .frame(width: idx == vm.stepIndex ? 22 : 8, height: 6)
                }
            }
            .padding(.vertical, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    EyebrowView(vm.currentStep.eyebrow, fontSize: 12)
                    switch vm.currentStep {
                    case .welcome:
                        welcomeView
                    case .steps:
                        stepsPermissionView
                    case .pocket:
                        pocketBatteryView
                    case .body:
                        bodyMetricsView
                    case .goal:
                        goalSetupView
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 16)
                .padding(.bottom, 24)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .onAppear {
            bodyHeightText = "\(envRef.env.preferences.height)"
            bodyWeightText = "\(Int(envRef.env.preferences.weight))"
            goalPreset = envRef.env.preferences.dailyGoalTarget
        }
    }

    // MARK: - Welcome

    private var welcomeView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Lightweight step counter.")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(palette.onSurface)

            VStack(alignment: .leading, spacing: 10) {
                bullet("wifi.slash", "Offline by design")
                bullet("battery.75percent", "Light on your battery")
                bullet("externaldrive.fill", "Set up automatic local backups")
                bullet("figure.walk", "Make progress without pressure")
            }
            .padding(.vertical, 6)

            SettingGroupView {
                SettingRowView(
                    title: vm.restoreState == OnboardingViewModel.restoreDone
                        ? "Backup restored (\(vm.restoredRows) days)"
                        : "Import step data",
                    summary: "Restore a backup file [Stepsy, Path, Paseo]",
                    systemIcon: "square.and.arrow.down",
                    showChevron: true,
                    action: { loadSampleOnboardingRestore() }
                )
                .accessibilityIdentifier("onboarding_import_button")
            }

            PrimaryButtonView("Get started") {
                vm.next()
            }
            .accessibilityIdentifier("onboarding_primary_button")
        }
    }

    private func bullet(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .foregroundColor(palette.accent)
            Text(text)
                .font(.system(size: 16))
                .foregroundColor(palette.onSurface)
        }
    }

    // MARK: - Steps Permission

    private var stepsPermissionView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Allow Stepsy to detect your steps")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(palette.onSurface)
            Text("Motion access is required to make use of your phone's step detection sensor.")
                .font(.system(size: 15))
                .foregroundColor(palette.accent)

            PanelView {
                VStack(spacing: 8) {
                    Text("\(StepFormatters.formatSteps(vm.steps))")
                        .font(StepsyTypography.hero(44))
                        .foregroundColor(palette.onSurface)
                    Text(vm.canTrack ? "Allowed · Take a few steps and watch the count grow." : "Not allowed yet")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(palette.accent)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            }

            HStack(spacing: 12) {
                SecondaryButtonView("Not now") { vm.next() }
                    .accessibilityIdentifier("onboarding_secondary_button")
                PrimaryButtonView(vm.canTrack ? "Continue" : "Allow") {
                    if vm.canTrack {
                        vm.next()
                    } else {
                        vm.requestStepAuthorization()
                    }
                }
                .accessibilityIdentifier("onboarding_primary_button")
            }
        }
    }

    // MARK: - Pocket / Battery

    private var pocketBatteryView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Count reliably in your pocket")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(palette.onSurface)
            Text("To keep your step count intact, allow Stepsy to run background tracking. It uses a low-power sensor and efficiently handles the data when you walk. The battery drain should be minimal.")
                .font(.system(size: 15))
                .foregroundColor(palette.accent)

            SettingGroupView {
                SettingRowView(
                    title: "Background App Refresh",
                    summary: vm.batteryExempt ? "Allowed for background work" : "Not allowed for background work",
                    systemIcon: "battery.100",
                    showChevron: false,
                    action: nil
                )
            }

            HStack(spacing: 12) {
                SecondaryButtonView("Not now") { vm.next() }
                PrimaryButtonView("Continue") { vm.next() }
                    .accessibilityIdentifier("onboarding_primary_button")
            }
        }
    }

    // MARK: - Body Metrics

    private var bodyMetricsView: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Personal details for estimates")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(palette.onSurface)
            Text("Height decides your step length, and weight the calorie burn estimate. Both stay on this phone only.")
                .font(.system(size: 15))
                .foregroundColor(palette.accent)

            SettingGroupView {
                HStack {
                    Text("Height")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(palette.onSurface)
                    Spacer()
                    TextField("180", text: $bodyHeightText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                        .textFieldStyle(.roundedBorder)
                    Text("cm")
                        .foregroundColor(palette.accent)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                SettingDividerView()

                HStack {
                    Text("Weight")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(palette.onSurface)
                    Spacer()
                    TextField("70", text: $bodyWeightText)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 80)
                        .textFieldStyle(.roundedBorder)
                    Text("kg")
                        .foregroundColor(palette.accent)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            let h = Int(bodyHeightText) ?? 180
            let w = Float(bodyWeightText) ?? 70
            let estStepLen = StepFormatters.estimatedStepLengthCm(heightCm: h)
            Text("Estimated step length: \(StepFormatters.fmtNumber2(estStepLen)) cm")
                .font(.system(size: 13))
                .foregroundColor(palette.accent)

            PrimaryButtonView("Continue") {
                envRef.env.preferences.height = max(1, min(250, h))
                envRef.env.preferences.weight = max(1, w)
                vm.next()
            }
            .accessibilityIdentifier("onboarding_primary_button")
        }
    }

    // MARK: - Goal Setup

    private var goalSetupView: some View {
        let h = Int(bodyHeightText) ?? envRef.env.preferences.height
        let w = Float(bodyWeightText) ?? envRef.env.preferences.weight
        let estStepLen = StepFormatters.estimatedStepLengthCm(heightCm: h)
        let km = StepFormatters.distanceFor(
            steps: goalPreset,
            stepLengthCm: estStepLen,
            system: envRef.env.preferences.unitSystem
        )
        let kcal = StepFormatters.caloriesFor(steps: goalPreset, weightKg: w)
        return VStack(alignment: .leading, spacing: 16) {
            Text("Picking a daily goal")
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(palette.onSurface)
            Text("Fill the progress bar on the home screen each day! You can select a preset, set your own, or switch it off entirely. You can adjust it dynamically as you wish, this setting doesn't affect your step data.")
                .font(.system(size: 15))
                .foregroundColor(palette.accent)

            PillSelectorView(
                options: [
                    (value: 0, label: "Off"),
                    (value: 5000, label: "5k"),
                    (value: 7000, label: "7k"),
                    (value: 10000, label: "10k"),
                ],
                selected: goalPreset,
                onSelect: { goalPreset = $0 }
            )

            if goalPreset > 0 {
                Text(String(format: "~%.1f %@ and %d kcal / day", km, StepFormatters.distanceUnit(for: envRef.env.preferences.unitSystem), kcal))
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(palette.onSurface)
            }

            SettingGroupView {
                SettingRowView(
                    title: "Encouraging reminders",
                    summary: "Optional progress in live notification, encouraging reminders as you come near the step goal and more. Recommended.",
                    systemIcon: "bell.badge",
                    showChevron: false,
                    action: nil
                )
            }

            PrimaryButtonView("Done") {
                envRef.env.preferences.dailyGoalTarget = goalPreset
                vm.finish()
                onFinished()
            }
            .accessibilityIdentifier("onboarding_done_button")
        }
    }

    private func loadSampleOnboardingRestore() {
        let sample = """
        {"step_history_list":["2026-01-01:8000","2026-01-02:10500"],"daily_goal":10000,"theme_mode":"system"}
        """.data(using: .utf8) ?? Data()
        vm.handleRestoreData(sample)
    }
}
