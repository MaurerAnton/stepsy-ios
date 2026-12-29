// SPDX-License-Identifier: GPL-3.0-only
// Screens/SettingsScreen.swift - Personal details, general preferences, appearance, backup, and debug tools.

import SwiftUI
import StepsyCore

public struct SettingsScreen: View {
    @ObservedObject public var vm: SettingsViewModel
    @Environment(\.stepsyPalette) private var palette
    public let onBack: () -> Void
    public let onOpenBackup: () -> Void

    @State private var hourlyOffClearData = false
    @State private var imperialFeet = "5"
    @State private var imperialInches = "11"
    @State private var mockDays = 1096
    @State private var mockHourly = true
    @State private var mockEffort: WalkEffort = .average
    @State private var mockFocus: WalkFocus = .balanced
    @State private var clearSteps = false
    @State private var clearSettingsFlag = false
    @State private var clearHourlyFlag = false
    @State private var clearHintsFlag = false

    public init(vm: SettingsViewModel, onBack: @escaping () -> Void, onOpenBackup: @escaping () -> Void) {
        self.vm = vm
        self.onBack = onBack
        self.onOpenBackup = onOpenBackup
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            palette.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ScreenHeaderView(title: "Settings", onBack: onBack)

                ScrollView {
                    VStack(spacing: 12) {
                        SectionLabelView("Personal details", topPadding: 8)
                        SettingGroupView {
                            SettingRowView(
                                title: "Height",
                                summary: vm.heightSummary,
                                systemIcon: "ruler",
                                action: {
                                    if vm.isImperial {
                                        let totalIn = StepFormatters.cmToTotalInches(vm.height)
                                        imperialFeet = "\(totalIn / 12)"
                                        imperialInches = "\(totalIn % 12)"
                                        vm.activeDialog = .heightImperial
                                    } else {
                                        vm.activeDialog = .heightMetric
                                    }
                                }
                            )
                            .accessibilityIdentifier("settings_height_row")
                            SettingDividerView()
                            SettingRowView(
                                title: "Step length",
                                summary: vm.stepLengthSummary,
                                systemIcon: "shoeprints.fill",
                                action: { vm.activeDialog = .stepLength }
                            )
                            .accessibilityIdentifier("settings_step_length_row")
                            SettingDividerView()
                            SettingRowView(
                                title: "Weight",
                                summary: vm.weightSummary,
                                systemIcon: "scalemass.fill",
                                action: { vm.activeDialog = .weight }
                            )
                            .accessibilityIdentifier("settings_weight_row")
                        }

                        SectionLabelView("General")
                        SettingGroupView {
                            SwitchSettingView(
                                title: "Accurate steps filtering",
                                summary: "Uses device motion analysis to reduce false steps while cycling or driving.",
                                systemIcon: "car.fill",
                                isOn: Binding(get: { vm.vehicleFilterEnabled }, set: { vm.setVehicleFilter($0) })
                            )
                            SettingDividerView()
                            SwitchSettingView(
                                title: "Hourly breakdown",
                                summary: "See how your steps are distributed throughout the day. Disable to hide the hourly chart.",
                                systemIcon: "clock.badge.checkmark",
                                isOn: Binding(
                                    get: { vm.hourlyBreakdown },
                                    set: { newVal in
                                        if newVal {
                                            vm.setHourlyBreakdown(enabled: true)
                                        } else {
                                            hourlyOffClearData = false
                                            vm.activeDialog = .hourlyOff
                                        }
                                    }
                                )
                            )
                            .accessibilityIdentifier("settings_hourly_toggle")
                            SettingDividerView()
                            SettingRowView(
                                title: "Unit system",
                                summary: vm.unitSummary,
                                systemIcon: "ruler",
                                action: { vm.activeDialog = .unitSystem }
                            )
                            .accessibilityIdentifier("settings_unit_row")
                            SettingDividerView()
                            SettingRowView(
                                title: "Day starts at",
                                summary: vm.dayStartSummary,
                                systemIcon: "clock",
                                action: { vm.activeDialog = .dayStartHour }
                            )
                            .accessibilityIdentifier("settings_day_start_row")
                            SettingDividerView()
                            SettingRowView(
                                title: "Date format",
                                summary: vm.dateFormatSummary,
                                systemIcon: "calendar",
                                action: { vm.activeDialog = .dateFormat }
                            )
                            .accessibilityIdentifier("settings_date_format_row")
                            SettingDividerView()
                            SettingRowView(
                                title: "First day of the week",
                                summary: vm.firstDaySummary,
                                systemIcon: "calendar.badge.clock",
                                action: { vm.activeDialog = .firstDayOfWeek }
                            )
                            .accessibilityIdentifier("settings_first_day_row")
                        }

                        SectionLabelView("Appearance")
                        SettingGroupView {
                            SettingRowView(title: "Language", summary: "English", systemIcon: "globe", action: nil)
                            SettingDividerView()
                            SettingRowView(title: "Theme", summary: vm.themeSummary, systemIcon: "paintbrush", showChevron: false, action: nil)
                            PillSelectorView(
                                options: SettingsViewModel.themeOptions,
                                selected: vm.theme,
                                onSelect: { chosen in vm.setTheme(chosen) }
                            )
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                        }

                        SectionLabelView("App data")
                        SettingGroupView {
                            SettingRowView(
                                title: "Backup",
                                summary: "Export and restore app data",
                                systemIcon: "externaldrive.fill",
                                action: onOpenBackup
                            )
                            .accessibilityIdentifier("settings_backup_row")
                            SettingDividerView()
                            SettingRowView(
                                title: "Restore hints",
                                summary: "Show dismissed or hidden hints again",
                                systemIcon: "lightbulb.fill",
                                action: { vm.activeDialog = .restoreHints }
                            )
                            .accessibilityIdentifier("settings_restore_hints_row")
                        }

                        SectionLabelView("Debug")
                        SettingGroupView {
                            SettingRowView(
                                title: "Generate mock data",
                                summary: "Populate 6 months, 1 year, or 3 years of walk history",
                                systemIcon: "wand.and.stars",
                                action: {
                                    mockDays = 1096
                                    mockHourly = true
                                    mockEffort = .average
                                    mockFocus = .balanced
                                    vm.activeDialog = .mockData
                                }
                            )
                            .accessibilityIdentifier("settings_mock_data_row")
                            SettingDividerView()
                            SettingRowView(
                                title: "Clear data",
                                systemIcon: "trash",
                                action: {
                                    clearSteps = false
                                    clearSettingsFlag = false
                                    clearHourlyFlag = false
                                    clearHintsFlag = false
                                    vm.activeDialog = .clearData
                                }
                            )
                            .accessibilityIdentifier("settings_clear_data_row")
                        }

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
        .sheet(item: Binding(
            get: { vm.activeDialog.map { DialogBox(dialog: $0) } },
            set: { vm.activeDialog = $0?.dialog }
        )) { box in
            dialogSheet(for: box.dialog)
                .presentationDetents([.medium, .large])
                .stepsyPresentationBackground(.clear)
        }
    }

    private struct DialogBox: Identifiable {
        let dialog: SettingsViewModel.ActiveDialog
        var id: String { "\(dialog)" }
    }

    @ViewBuilder
    private func dialogSheet(for dialog: SettingsViewModel.ActiveDialog) -> some View {
        switch dialog {
        case .heightMetric:
            NumberInputDialogView(
                title: "Height",
                initialText: "\(vm.height)",
                suffix: "cm",
                isValid: { input in
                    if let v = Int(input), (1...250).contains(v) { return true }
                    return false
                },
                onConfirm: { input in
                    if let v = Int(input) { vm.setHeight(cm: v) }
                    vm.activeDialog = nil
                },
                onDismiss: { vm.activeDialog = nil }
            )
        case .heightImperial:
            StepsyDialogShell(
                title: "Height",
                confirmTitle: "OK",
                dismissTitle: "Cancel",
                confirmEnabled: validImperialHeight,
                onDismiss: { vm.activeDialog = nil },
                onConfirm: {
                    let totalIn = (Int(imperialFeet) ?? 0) * 12 + (Int(imperialInches) ?? 0)
                    vm.setHeight(cm: max(1, min(250, StepFormatters.totalInchesToCm(totalIn))))
                    vm.activeDialog = nil
                }
            ) {
                HStack(spacing: 10) {
                    HStack {
                        TextField("ft", text: $imperialFeet)
                            .keyboardType(.numberPad)
                            .font(.system(size: 20, weight: .semibold))
                        Text("ft").foregroundColor(palette.accent)
                    }
                    .padding(12)
                    .background(palette.muted)
                    .clipShape(RoundedRectangle(cornerRadius: 14))

                    HStack {
                        TextField("in", text: $imperialInches)
                            .keyboardType(.numberPad)
                            .font(.system(size: 20, weight: .semibold))
                        Text("in").foregroundColor(palette.accent)
                    }
                    .padding(12)
                    .background(palette.muted)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
        case .stepLength:
            let isImp = vm.isImperial
            let range: ClosedRange<Float> = isImp ? 0.5...60.0 : 1.0...150.0
            let current = isImp ? vm.stepLength / StepFormatters.cmPerInch : vm.stepLength
            NumberInputDialogView(
                title: "Step length",
                initialText: StepFormatters.fmtNumber2(current),
                suffix: isImp ? "in" : "cm",
                allowDecimal: true,
                isValid: { input in
                    if input.trimmingCharacters(in: .whitespaces).isEmpty { return true }
                    let clean = input.replacingOccurrences(of: ",", with: ".")
                    if let v = Float(clean), range.contains(v) { return true }
                    return false
                },
                onConfirm: { input in
                    if input.trimmingCharacters(in: .whitespaces).isEmpty {
                        vm.setStepLength(cm: nil)
                    } else {
                        let clean = input.replacingOccurrences(of: ",", with: ".")
                        if let v = Float(clean) {
                            let cm = v * (isImp ? StepFormatters.cmPerInch : 1.0)
                            vm.setStepLength(cm: cm)
                        }
                    }
                    vm.activeDialog = nil
                },
                onDismiss: { vm.activeDialog = nil }
            )
        case .weight:
            let isImp = vm.isImperial
            let maxVal = isImp ? 1100 : 500
            NumberInputDialogView(
                title: "Weight",
                initialText: StepFormatters.weightDialogInitial(kg: vm.weight, imperial: isImp),
                suffix: isImp ? "lbs" : "kg",
                isValid: { input in
                    if let v = Int(input), (1...maxVal).contains(v) { return true }
                    return false
                },
                onConfirm: { input in
                    vm.setWeightFromInput(input)
                    vm.activeDialog = nil
                },
                onDismiss: { vm.activeDialog = nil }
            )
        case .unitSystem:
            StringChoiceDialog(
                title: "Unit system",
                options: SettingsViewModel.unitOptions,
                selected: vm.unitSystem.rawValue,
                onSelect: { chosen in
                    vm.setUnitSystem(chosen)
                    vm.activeDialog = nil
                },
                onDismiss: { vm.activeDialog = nil }
            )
        case .dayStartHour:
            let opts = vm.dayStartOptions.map { (value: $0.value, label: $0.label) }
            ChoiceOptionDialog(
                title: "Day starts at",
                description: "Choose when your day begins. Steps taken before this time will count toward the previous day. Selecting a new day start time will not affect your step data, which is always assigned to a specific date.",
                options: opts,
                selected: vm.dayStartHour,
                onSelect: { hour in
                    vm.setDayStartHour(hour)
                    vm.activeDialog = nil
                },
                onDismiss: { vm.activeDialog = nil }
            )
        case .dateFormat:
            StringChoiceDialog(
                title: "Date format",
                options: SettingsViewModel.dateFormatOptions,
                selected: vm.dateFormat,
                onSelect: { fmt in
                    vm.setDateFormat(fmt)
                    vm.activeDialog = nil
                },
                onDismiss: { vm.activeDialog = nil }
            )
        case .firstDayOfWeek:
            ChoiceOptionDialog(
                title: "First day of the week",
                options: SettingsViewModel.weekdayOptions,
                selected: vm.firstDayOfWeek,
                onSelect: { day in
                    vm.setFirstDayOfWeek(day)
                    vm.activeDialog = nil
                },
                onDismiss: { vm.activeDialog = nil }
            )
        case .language:
            EmptyView()
                .onAppear { vm.activeDialog = nil }
        case .restoreHints:
            StepsyDialogShell(
                title: "Restore hints",
                confirmTitle: "OK",
                dismissTitle: "Cancel",
                onDismiss: { vm.activeDialog = nil },
                onConfirm: {
                    vm.restoreHints()
                    vm.activeDialog = nil
                }
            ) {
                Text("All hints will be shown again.")
                    .font(.system(size: 15))
                    .foregroundColor(palette.onSurface)
            }
        case .hourlyOff:
            StepsyDialogShell(
                title: "Turn off hourly breakdown?",
                confirmTitle: "Turn off",
                dismissTitle: "Cancel",
                onDismiss: { vm.activeDialog = nil },
                onConfirm: {
                    vm.setHourlyBreakdown(enabled: false, clearData: hourlyOffClearData)
                    vm.activeDialog = nil
                }
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("No more hourly step data will be recorded. Are you sure?")
                        .font(.system(size: 14))
                        .foregroundColor(palette.onSurface)
                    Button {
                        hourlyOffClearData.toggle()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: hourlyOffClearData ? "checkmark.square.fill" : "square")
                                .foregroundColor(palette.onSurface)
                            Text("Clear saved hourly data")
                                .font(.system(size: 14))
                                .foregroundColor(palette.onSurface)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        case .mockData:
            StepsyDialogShell(
                title: "Generate mock data",
                confirmTitle: "Generate",
                dismissTitle: "Cancel",
                onDismiss: { vm.activeDialog = nil },
                onConfirm: {
                    vm.generateMockData(days: mockDays, hourly: mockHourly, effort: mockEffort, focus: mockFocus)
                    vm.activeDialog = nil
                }
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Replace existing step data with random-looking history (daily totals, and optionally hourly data). This can't be undone.")
                        .font(.system(size: 13))
                        .foregroundColor(palette.accent)
                    PillSelectorView(
                        options: [
                            (value: 180, label: "6 months"),
                            (value: 365, label: "1 year"),
                            (value: 1096, label: "3 years"),
                        ],
                        selected: mockDays,
                        onSelect: { mockDays = $0 }
                    )
                    PillSelectorView(
                        options: [
                            (value: true, label: "With hourly data"),
                            (value: false, label: "No hourly data"),
                        ],
                        selected: mockHourly,
                        onSelect: { mockHourly = $0 }
                    )
                    PillSelectorView(
                        options: WalkEffort.allCases.map { (value: $0, label: $0.label) },
                        selected: mockEffort,
                        onSelect: { mockEffort = $0 }
                    )
                    PillSelectorView(
                        options: WalkFocus.allCases.map { (value: $0, label: $0.label) },
                        selected: mockFocus,
                        onSelect: { mockFocus = $0 }
                    )
                }
            }
        case .clearData:
            StepsyDialogShell(
                title: "Clear data",
                confirmTitle: "OK",
                dismissTitle: "Cancel",
                onDismiss: { vm.activeDialog = nil },
                onConfirm: {
                    if clearSteps { vm.clearAllSteps() }
                    if clearSettingsFlag { vm.clearSettings() }
                    if clearHintsFlag { vm.clearHints() }
                    if clearHourlyFlag { vm.setHourlyBreakdown(enabled: false, clearData: true) }
                    vm.activeDialog = nil
                }
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("All step data", isOn: $clearSteps)
                    Toggle("Settings", isOn: $clearSettingsFlag)
                    Toggle("Hourly step data", isOn: $clearHourlyFlag)
                    Toggle("Reset hints", isOn: $clearHintsFlag)
                }
                .font(.system(size: 15))
                .foregroundColor(palette.onSurface)
            }
        }
    }

    private var validImperialHeight: Bool {
        let ft = Int(imperialFeet) ?? 0
        let ins = Int(imperialInches) ?? 0
        let total = ft * 12 + ins
        return (12...98).contains(total)
    }
}
