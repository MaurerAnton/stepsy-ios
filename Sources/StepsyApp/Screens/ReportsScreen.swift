// SPDX-License-Identifier: GPL-3.0-only
// Screens/ReportsScreen.swift - Period comparison reports, insights, charts, time-of-day rhythm, and milestones.

import SwiftUI
import Combine
import StepsyCore

public struct ReportsScreen: View {
    @ObservedObject public var vm: ReportsViewModel
    @Environment(\.stepsyPalette) private var palette
    public let onBack: () -> Void
    @EnvironmentObject private var envHolder: AppEnvironmentReference

    public init(vm: ReportsViewModel, onBack: @escaping () -> Void) {
        self.vm = vm
        self.onBack = onBack
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            palette.background.ignoresSafeArea()
            VStack(spacing: 0) {
                ScreenHeaderView(title: "Reports", onBack: onBack)
                if !vm.hasHistory {
                    ScrollView {
                        PanelView {
                            Text("Nothing to report yet. Come back after a day or two of walking.")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundColor(palette.accent)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 32)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 24)
                    }
                } else {
                    ScrollView {
                        VStack(spacing: 14) {
                            if let r = vm.report, r.isEmpty {
                                PanelView {
                                    Text("No steps recorded in this period")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(palette.accent)
                                        .multilineTextAlignment(.center)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 24)
                                }
                                .padding(.top, 16)
                            }
                            if let report = vm.report, !report.isEmpty {
                                heroSection(report)
                                if !vm.insightsText.isEmpty {
                                    insightsSection
                                }
                                if !vm.isSingleDay {
                                    chartSection(report)
                                }
                                if vm.shouldShowDayParts {
                                    SectionLabelView("Time of day")
                                    DayPartsPanelView(
                                        stats: vm.dayParts,
                                        headline: vm.dayPartsHeadline,
                                        detail: vm.dayPartsDetail
                                    )
                                }
                                if !vm.milestones.isEmpty {
                                    SectionLabelView("New milestones")
                                    milestoneGrid(vm.milestones)
                                }
                            }
                            Spacer().frame(height: 140)
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }

            if vm.hasHistory {
                floatingControls
            }
        }
        .onAppear {
            vm.load()
        }
        .sheet(isPresented: $vm.showCustomRangeDialog) {
            customRangeSheet
        }
    }

    // MARK: - Hero Section

    private func heroSection(_ report: PeriodReport) -> some View {
        let totalInt = Int(min(report.totalSteps, Int64(Int.max)))
        return VStack(spacing: 8) {
            if report.inProgress {
                EyebrowView("So far", fontSize: 12)
            }
            CountTextView(totalInt, fontSize: 48, color: palette.onSurface)
            Text(StepFormatters.stepsWord(totalInt).uppercased())
                .font(.system(size: 12, weight: .semibold))
                .tracking(2.0)
                .foregroundColor(palette.accent)

            if !vm.isSingleDay && report.loggedDays < report.expectedDays {
                Text("\(report.loggedDays) of \(report.expectedDays) days logged")
                    .font(.system(size: 15))
                    .foregroundColor(palette.onSurface.opacity(0.6))
            }

            HStack(spacing: 10) {
                StatPillView(
                    systemIcon: "figure.walk",
                    text: StepFormatters.distanceDisplay(
                        steps: totalInt,
                        stepLengthCm: envHolder.env.preferences.stepLength,
                        system: envHolder.env.preferences.unitSystem
                    ),
                    tint: palette.distance
                )
                StatPillView(
                    systemIcon: "flame.fill",
                    text: StepFormatters.caloriesDisplay(
                        steps: totalInt,
                        weightKg: envHolder.env.preferences.weight
                    ),
                    tint: palette.flame
                )
            }
            .padding(.top, 4)
        }
        .padding(.top, 10)
    }

    // MARK: - Insights

    private var insightsSection: some View {
        PanelView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(vm.insightsText.enumerated()), id: \.offset) { _, text in
                    HStack(alignment: .top, spacing: 10) {
                        Text(">")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(palette.accent)
                        Text(text)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(palette.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(16)
        }
        .accessibilityIdentifier("reports_insights_panel")
    }

    // MARK: - Chart Section

    @ViewBuilder
    private func chartSection(_ report: PeriodReport) -> some View {
        statsBlock(report)
        SectionLabelView(vm.sectionTitle(for: report.bucket, kind: report.period.kind))
        PanelView {
            VStack(spacing: 8) {
                StepsBarChartView(
                    values: report.bars.map { $0.avgPerDay },
                    labels: report.bars.map { vm.barLabel(for: $0) },
                    goal: vm.goal,
                    selectedIndex: report.period.kind == .week ? vm.selectedWeekBarIndex : nil,
                    boldIndex: report.barIndexOfToday,
                    showValues: report.period.kind == .custom && report.bars.count <= 14,
                    onBarClick: weekBarClickHandler
                )
                .frame(height: 160)
                .padding(14)
            }
        }

        if report.period.kind == .week, let sel = vm.selectedWeekBarIndex, sel < report.bars.count {
            let bar = report.bars[sel]
            let label = StepFormatters.formatDate(bar.start, pattern: vm.dateFormat)
            Text("\(label) · \(StepFormatters.stepsFormatted(Int(bar.steps)))")
                .font(.system(size: 13))
                .foregroundColor(palette.onSurface.opacity(0.65))
        }
    }

    private var weekBarClickHandler: ((Int) -> Void)? {
        guard vm.report?.period.kind == .week else { return nil }
        return { idx in
            vm.selectedWeekBarIndex = (vm.selectedWeekBarIndex == idx) ? nil : idx
        }
    }

    private func statsBlock(_ report: PeriodReport) -> some View {
        PanelView {
            VStack(spacing: 0) {
                HStack {
                    Text("Best day")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(palette.accent)
                    Spacer()
                    if let best = report.bestDay {
                        let isAllTimeBest = report.insights.contains {
                            if case .topDay(let d, _, let rank) = $0 { return rank == 1 && d == best.date }
                            return false
                        }
                        if isAllTimeBest {
                            Image(systemName: "star.fill")
                                .font(.system(size: 13))
                                .foregroundColor(palette.special)
                        }
                        Text("\(StepFormatters.formatDate(best.date, pattern: vm.dateFormat)) · \(StepFormatters.formatSteps(best.steps))")
                            .font(StepsyTypography.mediumCount(15))
                            .foregroundColor(palette.onSurface)
                    } else {
                        Text("—")
                            .font(StepsyTypography.mediumCount(15))
                            .foregroundColor(palette.onSurface)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)

                if report.goal > 0 {
                    Divider().opacity(0.4).padding(.horizontal, 16)
                    HStack {
                        Text("Goal reached")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(palette.accent)
                        Spacer()
                        Text("\(report.goalDays) of \(report.loggedDays)")
                            .font(StepsyTypography.mediumCount(15))
                            .foregroundColor(palette.onSurface)
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)

                    if report.longestGoalRun >= 2 {
                        Divider().opacity(0.4).padding(.horizontal, 16)
                        HStack {
                            Text("Longest goal run")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(palette.accent)
                            Spacer()
                            Text(StepFormatters.daysWithCount(report.longestGoalRun))
                                .font(StepsyTypography.mediumCount(15))
                                .foregroundColor(palette.onSurface)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                    }
                }
            }
        }
    }

    // MARK: - Milestone Grid

    private func milestoneGrid(_ items: [MilestoneRecord]) -> some View {
        let rows = stride(from: 0, to: items.count, by: 4).map { Array(items[$0..<min($0 + 4, items.count)]) }
        return VStack(spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, m in
                        VStack(spacing: 4) {
                            Text(StepFormatters.milestoneBadge(m.milestone))
                                .font(.system(size: 26))
                            Text(StepFormatters.formatShortSteps(Int64(m.milestone)))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(palette.onSurface)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 80)
                        .background(palette.onSurface.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    }
                    if row.count < 4 {
                        ForEach(0..<(4 - row.count), id: \.self) { _ in
                            Spacer().frame(maxWidth: .infinity)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Floating Bottom Controls

    private var floatingControls: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    vm.shiftPeriod(direction: -1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(palette.onSurface.opacity(vm.canShiftPrevious ? 1.0 : 0.3))
                        .frame(width: 42, height: 42)
                }
                .disabled(!vm.canShiftPrevious)
                .accessibilityIdentifier("reports_prev_period")

                Spacer()

                Button {
                    if vm.kind == .custom {
                        vm.openCustomRangePicker()
                    }
                } label: {
                    Text(vm.navigationLabel)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(palette.onSurface)
                        .multilineTextAlignment(.center)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("reports_period_label")

                Spacer()

                Button {
                    vm.shiftPeriod(direction: 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(palette.onSurface.opacity(vm.canShiftNext ? 1.0 : 0.3))
                        .frame(width: 42, height: 42)
                }
                .disabled(!vm.canShiftNext)
                .accessibilityIdentifier("reports_next_period")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(palette.dialogSurface)
            .clipShape(Capsule())
            .shadow(color: .black.opacity(0.14), radius: 8, y: 3)
            .padding(.horizontal, 18)

            PillSelectorView(
                options: [
                    (value: ReportKind.week, label: "Week"),
                    (value: ReportKind.month, label: "Month"),
                    (value: ReportKind.year, label: "Year"),
                    (value: ReportKind.custom, label: "Custom"),
                ],
                selected: vm.kind,
                onSelect: { k in
                    if k == .custom {
                        vm.openCustomRangePicker()
                    } else {
                        vm.switchKind(k)
                    }
                }
            )
            .padding(.horizontal, 18)
        }
        .padding(.bottom, 14)
    }

    // MARK: - Custom Range Sheet

    private var customRangeSheet: some View {
        let minD = vm.bounds?.firstDate ?? vm.today
        let maxD = vm.today
        return VStack(spacing: 14) {
            Text("Choose a range")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(palette.onSurface)

            MonthCalendarView(
                selectedDate: vm.today,
                minDate: minD,
                maxDate: maxD,
                firstDayOfWeek: vm.firstDow,
                heat: pickerHeatMap,
                showHeader: true,
                outlineSelected: false,
                onSelect: { d in vm.pickerSelectDate(d) }
            )

            HStack(spacing: 8) {
                ForEach([7, 30, 90], id: \.self) { days in
                    FilterChipLabelView("\(days) days", isSelected: vm.pickerSpanDays == days) {
                        vm.pickerApplyPreset(days: days)
                    }
                    .accessibilityIdentifier("range_preset_\(days)")
                }
            }

            if !vm.isPickerValid && vm.pickerSpanDays > 0 {
                Text("Ranges can span up to \(ReportsViewModel.maxCustomRangeDays) days")
                    .font(.system(size: 13))
                    .foregroundColor(palette.special)
            }

            HStack(spacing: 12) {
                SecondaryButtonView("Cancel") {
                    vm.showCustomRangeDialog = false
                }
                PrimaryButtonView("OK", isEnabled: vm.isPickerValid) {
                    vm.confirmPicker()
                }
                .accessibilityIdentifier("custom_range_confirm")
            }
        }
        .padding(22)
        .presentationDetents([.large])
        .stepsyPresentationBackground(palette.dialogSurface)
    }

    private var pickerHeatMap: [Date: Float] {
        var map: [Date: Float] = [:]
        if let r = vm.pickerRange {
            var d = r.start
            while d <= r.end {
                map[d] = 1.0
                d = StepFormatters.addDays(d, 1)
            }
        } else if let a = vm.pickerAnchor {
            map[a] = 1.0
        }
        return map
    }
}

public final class AppEnvironmentReference: ObservableObject {
    public let env: AppEnvironment
    public init(env: AppEnvironment) {
        self.env = env
    }
}
