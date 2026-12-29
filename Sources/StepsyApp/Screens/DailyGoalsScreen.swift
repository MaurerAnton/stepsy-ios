// SPDX-License-Identifier: GPL-3.0-only
// Screens/DailyGoalsScreen.swift - Daily step goal presets/custom input and encouraging notification controls.

import SwiftUI
import StepsyCore

public struct DailyGoalsScreen: View {
    @ObservedObject public var vm: DailyGoalsViewModel
    @Environment(\.stepsyPalette) private var palette
    public let onBack: () -> Void

    @State private var showCustomGoalDialog = false
    @State private var customGoalText = ""

    public init(vm: DailyGoalsViewModel, onBack: @escaping () -> Void) {
        self.vm = vm
        self.onBack = onBack
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            palette.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ScreenHeaderView(title: "Daily Goal", onBack: onBack) {
                    CircleIconButtonView(accessibilityLabel: "Goal Help", action: { vm.showHelpDialog = true }) {
                        Image(systemName: "questionmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(palette.onSurface)
                    }
                }

                ScrollView {
                    VStack(spacing: 16) {
                        goalHeroCard

                        if vm.goal > 0 {
                            SectionLabelView("Goal alerts")
                            goalAlertsGroup
                        }

                        SectionLabelView("Notifications")
                        generalNotificationsGroup

                        Spacer().frame(height: 40)
                    }
                    .padding(.horizontal, 16)
                }
            }

            if let toast = vm.toastMessage {
                ToastBannerView(message: toast, isSuccess: true)
                    .padding(.bottom, 24)
                    .onAppear {
                        Task { @MainActor in
                            try? await Task.sleep(nanoseconds: 2_500_000_000)
                            vm.toastMessage = nil
                        }
                    }
            }
        }
        .onAppear { vm.load() }
        .sheet(isPresented: $vm.showGoalDialog) {
            customGoalSheet
        }
        .sheet(isPresented: $vm.showProgressChoiceDialog) {
            stepNotificationChoiceSheet
        }
        .sheet(isPresented: $vm.showSoundAlertsDialog) {
            soundAndAlertsSheet
        }
        .alert("Daily Goal", isPresented: $vm.showHelpDialog) {
            Button("OK", role: .cancel) { vm.showHelpDialog = false }
        } message: {
            Text("The Daily Goal in Stepsy is a flexible way to track your personal goals. You set the target and customize the motivational features however you like. You'll never be judged for your \"days off\".\n\nYou can change your goal anytime. It doesn't affect your step count data.")
        }
    }

    // MARK: - Goal Hero Card

    private var goalHeroCard: some View {
        var pillOptions: [(value: Int, label: String)] = vm.goalPresets.map { (value: $0.value, label: $0.label) }
        pillOptions.append((value: -1, label: "Custom"))
        let selected: Int? = vm.isPresetGoal ? vm.goal : -1

        return PanelView {
            VStack(spacing: 14) {
                if vm.goal > 0 {
                    CountTextView(vm.goal, fontSize: 48, color: palette.onSurface)
                    Text(StepFormatters.stepsWord(vm.goal).uppercased())
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(2.0)
                        .foregroundColor(palette.accent)
                } else {
                    Text("No goal")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(palette.onSurface)
                }

                PillSelectorView(
                    options: pillOptions,
                    selected: selected,
                    onSelect: { value in
                        if value < 0 {
                            customGoalText = ""
                            vm.showGoalDialog = true
                        } else {
                            vm.setGoal(value)
                        }
                    }
                )
                .padding(.top, 4)
            }
            .padding(.vertical, 18)
            .padding(.horizontal, 12)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            customGoalText = vm.goal > 0 ? "\(vm.goal)" : ""
            vm.showGoalDialog = true
        }
    }

    // MARK: - Goal Alerts

    private var goalAlertsGroup: some View {
        SettingGroupView {
            SwitchSettingView(
                title: "Notify when reached",
                systemIcon: "megaphone.fill",
                isOn: Binding(get: { vm.dailyGoalNotification }, set: { vm.setDailyGoalNotification($0) })
            )
            SettingDividerView()
            SwitchSettingView(
                title: "Encouraging notifications",
                summary: "Up to two reminders a day as you get closer to your goal",
                systemIcon: "bell.badge.fill",
                isOn: Binding(get: { vm.encouragingNotifications }, set: { vm.setEncouragingNotifications($0) })
            )

            if vm.encouragingNotifications {
                SettingDividerView()
                VStack(spacing: 12) {
                    PillSelectorView(
                        options: [
                            (value: 1, label: "One reminder"),
                            (value: 2, label: "Two reminders"),
                        ],
                        selected: vm.twoReminders ? 2 : 1,
                        onSelect: { count in
                            vm.selectReminderCount(two: count == 2)
                        }
                    )

                    if vm.twoReminders {
                        VStack(spacing: 10) {
                            HStack {
                                Text("Low (\(Int((vm.lowThreshold * 100).rounded()))%)")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(palette.accent)
                                Slider(value: Binding(
                                    get: { Double(vm.lowThreshold) },
                                    set: { newVal in
                                        vm.lowThreshold = min(Float(newVal), vm.highThreshold - 0.05)
                                        vm.clampThresholds()
                                    }
                                ), in: 0.10...0.90, step: 0.05) { editing in
                                    if !editing { vm.commitReminders() }
                                }
                            }
                            HStack {
                                Text("High (\(Int((vm.highThreshold * 100).rounded()))%)")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(palette.accent)
                                Slider(value: Binding(
                                    get: { Double(vm.highThreshold) },
                                    set: { newVal in
                                        vm.highThreshold = max(Float(newVal), vm.lowThreshold + 0.05)
                                        vm.clampThresholds()
                                    }
                                ), in: 0.15...0.95, step: 0.05) { editing in
                                    if !editing { vm.commitReminders() }
                                }
                            }
                        }
                    } else {
                        HStack {
                            Text("Goal threshold (\(Int((vm.lowThreshold * 100).rounded()))%)")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(palette.accent)
                            Slider(value: Binding(
                                get: { Double(vm.lowThreshold) },
                                set: { newVal in
                                    vm.lowThreshold = Float(newVal)
                                    vm.highThreshold = Float(newVal)
                                    vm.clampThresholds()
                                }
                            ), in: 0.10...0.95, step: 0.05) { editing in
                                if !editing { vm.commitReminders() }
                            }
                        }
                    }

                    Text(vm.reminderSummary)
                        .font(.system(size: 12))
                        .foregroundColor(palette.accent.opacity(0.8))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                SettingDividerView()
                SettingRowView(
                    title: "Send a sample",
                    summary: vm.sampleEncouragingPreview,
                    systemIcon: "bell.and.waves.left.and.right.fill",
                    showChevron: false,
                    action: { vm.sendSampleEncouragingNotification() }
                )
                .accessibilityIdentifier("send_sample_encouraging_row")
            }
        }
    }

    // MARK: - Notifications Group

    private var generalNotificationsGroup: some View {
        SettingGroupView {
            SettingRowView(
                title: "Step notification",
                summary: vm.stepNotificationModeLabel,
                systemIcon: "chart.bar.fill",
                action: { vm.showProgressChoiceDialog = true }
            )
            .accessibilityIdentifier("step_notification_row")

            SettingDividerView()

            SettingRowView(
                title: "Sound and alerts",
                summary: "Choose a notification type",
                systemIcon: "gearshape.fill",
                action: { vm.showSoundAlertsDialog = true }
            )
            .accessibilityIdentifier("sound_alerts_row")
        }
    }

    // MARK: - Sheets

    private var customGoalSheet: some View {
        NumberInputDialogView(
            title: "Daily step goal",
            initialText: customGoalText,
            suffix: "steps",
            isValid: { input in
                if let v = Int(input.trimmingCharacters(in: .whitespaces)), v > 0 && v <= 999_999 {
                    return true
                }
                return false
            },
            onConfirm: { input in
                if let v = Int(input.trimmingCharacters(in: .whitespaces)) {
                    vm.setGoal(v)
                }
                vm.showGoalDialog = false
            },
            onDismiss: { vm.showGoalDialog = false }
        )
        .presentationDetents([.medium])
        .stepsyPresentationBackground(.clear)
    }

    private var stepNotificationChoiceSheet: some View {
        let selectedChoice: Int = {
            if vm.liveNotification { return 3 }
            return vm.showProgressbarInNotification ? 2 : 1
        }()
        return ChoiceOptionDialog(
            title: "Step notification",
            options: [
                (value: 0, label: "Off"),
                (value: 1, label: "Step count only"),
                (value: 2, label: "Step count + goal progress"),
                (value: 3, label: "Live notification (unstable)"),
            ],
            selected: selectedChoice,
            onSelect: { choice in
                if choice == 0 {
                    vm.setStepNotificationChoice(1)
                } else {
                    vm.setStepNotificationChoice(choice)
                }
            },
            onDismiss: { vm.showProgressChoiceDialog = false }
        )
        .presentationDetents([.medium])
        .stepsyPresentationBackground(.clear)
    }

    private var soundAndAlertsSheet: some View {
        StepsyDialogShell(title: "Sound and alerts", confirmTitle: nil, dismissTitle: "Close", onDismiss: { vm.showSoundAlertsDialog = false }, onConfirm: nil) {
            SettingGroupView {
                SettingRowView(title: "Encouraging reminders", summary: "Get reminded as you close in on your goal", systemIcon: "bell", showChevron: false, action: nil)
                SettingDividerView()
                SettingRowView(title: "Step progress", summary: "Today's step count", systemIcon: "figure.walk", showChevron: false, action: nil)
                SettingDividerView()
                SettingRowView(title: "Goal reached", summary: "A hit when you reach your daily step goal", systemIcon: "target", showChevron: false, action: nil)
                SettingDividerView()
                SettingRowView(title: "Milestones", summary: "Get notified when you reach step milestones", systemIcon: "trophy", showChevron: false, action: nil)
            }
        }
        .presentationDetents([.medium])
        .stepsyPresentationBackground(.clear)
    }
}
