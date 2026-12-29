// SPDX-License-Identifier: GPL-3.0-only
// Screens/HomeScreen.swift - Main Stepsy dashboard with hero counter, charts, calendar, pause controls, and dialogs.

import SwiftUI
import StepsyCore

public enum AppRoute: Hashable {
    case reports
    case dailyGoals
    case settings
    case backup
    case about
    case achievements(milestone: Int?)
    case widgets
}

public struct HomeScreen: View {
    @EnvironmentObject private var vm: HomeViewModel
    @Environment(\.stepsyPalette) private var palette
    @Environment(\.scenePhase) private var scenePhase

    @State private var showEditSteps = false
    @State private var editStepsInitial = ""
    @State private var showMonthPicker = false
    @State private var showPauseTimePicker = false
    @State private var customPauseHour = 12
    @State private var customPauseMinute = 30
    @State private var showHeroHintBanner = false
    @State private var showCalendarHintBanner = false
    @State private var showStepHintBanner = false
    @State private var showTextEditSimulatorSheet = false
    @State private var simulatorStepInput = ""

    public let navigate: (AppRoute) -> Void

    public init(navigate: @escaping (AppRoute) -> Void) {
        self.navigate = navigate
    }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            palette.background.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(spacing: 16) {
                        filterPillsRow
                        heroSection
                        chartPanel
                        calendarPanel
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 96)
                }
                .refreshable {
                    vm.refreshAll()
                }
            }

            // Pause FAB
            pauseFAB
                .padding(.trailing, 18)
                .padding(.bottom, 20)

            // Toast overlay
            if let toast = vm.toastMessage {
                ToastBannerView(message: toast.message, isSuccess: toast.isSuccess)
                    .padding(.bottom, 78)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                            withAnimation {
                                if vm.toastMessage?.id == toast.id {
                                    vm.toastMessage = nil
                                }
                            }
                        }
                    }
            }
        }
        .onAppear {
            vm.refreshAll()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                if simulatorStepInput.isEmpty && !vm.isTodayView && vm.pickedDay != nil {
                    vm.jumpToToday()
                }
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                vm.refreshAll()
            }
        }
        .sheet(isPresented: $vm.showEditStepsDialog) {
            editStepsSheet
        }
        .sheet(isPresented: $vm.showPauseSheet) {
            pauseStepCountingSheet
        }
        .sheet(isPresented: $showMonthPicker) {
            filterPickerSheet
        }
        .alert("Lower Step Count", isPresented: Binding(
            get: { vm.pendingDecreaseValue != nil },
            set: { if !$0 { vm.pendingDecreaseValue = nil } }
        )) {
            Button("Cancel", role: .cancel) { vm.pendingDecreaseValue = nil }
            Button("Continue") { vm.confirmPendingDecrease() }
        } message: {
            Text("This value is lower than your current step count. Do you want to continue?")
        }
        .alert("Daily Goal", isPresented: $vm.showDailyGoalHelp) {
            Button("OK", role: .cancel) { vm.showDailyGoalHelp = false }
        } message: {
            Text("The Daily Goal in Stepsy is a flexible way to track your personal goals. You set the target and customize the motivational features however you like. You'll never be judged for your \"days off\".\n\nYou can change your goal anytime. It doesn't affect your step count data.")
        }
        .alert("Hint", isPresented: $showHeroHintBanner) {
            Button("OK", role: .cancel) { showHeroHintBanner = false }
        } message: {
            Text("Swipe left or right on your step count to quickly compare past days or date ranges")
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack {
            if vm.showTodayButton {
                Button {
                    vm.jumpToToday()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 12, weight: .bold))
                        Text("TODAY")
                            .font(.system(size: 12, weight: .semibold))
                            .tracking(1.6)
                    }
                    .foregroundColor(palette.onSurface)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(palette.muted)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("today_jump_button")
            }
            Spacer()
            HStack(spacing: 10) {
                Button {
                    navigate(.achievements(milestone: vm.singleNewMilestone))
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Circle()
                            .fill(palette.muted)
                            .frame(width: 40, height: 40)
                            .overlay {
                                Image(systemName: vm.hasNewMilestones ? "trophy.fill" : "trophy")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(palette.onSurface)
                            }
                        if vm.hasNewMilestones {
                            Circle()
                                .fill(palette.special)
                                .frame(width: 8, height: 8)
                                .offset(x: 1, y: -1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Achievements")
                .accessibilityIdentifier("open_achievements_button")

                Menu {
                    Button {
                        navigate(.reports)
                    } label: {
                        Label("Reports", systemImage: "chart.bar.doc.horizontal")
                    }
                    .accessibilityIdentifier("menu_reports")
                    Button {
                        navigate(.dailyGoals)
                    } label: {
                        Label("Daily Goal", systemImage: "target")
                    }
                    .accessibilityIdentifier("menu_daily_goals")
                    Button {
                        navigate(.widgets)
                    } label: {
                        Label("Widgets Preview", systemImage: "square.grid.2x2")
                    }
                    .accessibilityIdentifier("menu_widgets")
                    Button {
                        navigate(.settings)
                    } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("menu_settings")
                    Button {
                        navigate(.about)
                    } label: {
                        Label("About", systemImage: "info.circle")
                    }
                    .accessibilityIdentifier("menu_about")
                } label: {
                    Circle()
                        .fill(palette.muted)
                        .frame(width: 40, height: 40)
                        .overlay {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundColor(palette.onSurface)
                        }
                }
                .accessibilityLabel("Menu")
                .accessibilityIdentifier("overflow_menu_button")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - Filter Pills

    private var filterPillsRow: some View {
        let options = vm.filterOptions
        return PillSelectorView(
            options: options.map { ($0.selection, $0.label) },
            selected: vm.pickedDay == nil ? vm.selection : (vm.pickedDay == vm.today ? .range(.today) : nil),
            onLongClick: { showMonthPicker = true },
            onSelect: { sel in vm.selectFilter(sel) }
        )
    }

    // MARK: - Hero Section

    private var heroSection: some View {
        VStack(spacing: 10) {
            // Header eyebrow
            Text(viewHeaderTitle.uppercased())
                .font(.system(size: 12, weight: .semibold))
                .tracking(2.0)
                .foregroundColor(palette.accent)
                .accessibilityIdentifier("hero_header_title")

            // Step count (tap to edit)
            Button {
                if vm.isEditable {
                    editStepsInitial = "\(vm.summary.steps)"
                    vm.showEditStepsDialog = true
                }
            } label: {
                VStack(spacing: 0) {
                    CountTextView(vm.summary.steps, fontSize: 56, color: palette.onSurface)
                    Text(StepFormatters.stepsWord(vm.summary.steps).uppercased())
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(2.0)
                        .foregroundColor(palette.accent)
                }
            }
            .buttonStyle(.plain)
            .disabled(!vm.isEditable)

            if vm.goal > 0 {
                HeroProgressBarView(progress: vm.progress)
                    .padding(.horizontal, 12)
                    .padding(.top, 4)

                HStack {
                    if !vm.isDayView {
                        Text("Goal reached \(vm.summary.goalDays) \(vm.summary.goalDays == 1 ? "time" : "times")")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(palette.accent)
                    }
                    Spacer()
                    if let mult = vm.goalMultiplierText {
                        let lapIdx = Int(max(0, vm.progress))
                        Text(mult)
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(palette.lapColor(forLap: lapIdx))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(palette.lapColor(forLap: lapIdx).opacity(0.16))
                            .clipShape(Capsule())
                            .accessibilityIdentifier("goal_lap_multiplier")
                    }
                }
                .padding(.horizontal, 12)
            }

            // Stat pills row
            HStack(spacing: 10) {
                StatPillView(
                    systemIcon: "figure.walk",
                    text: StepFormatters.distanceDisplay(
                        steps: vm.summary.steps,
                        stepLengthCm: vm.currentStepLengthCm,
                        system: vm.currentUnitSystem
                    ),
                    tint: palette.distance,
                    glow: vm.heroReached
                )
                .accessibilityIdentifier("distance_stat_pill")

                if vm.isDayView {
                    StatPillView(
                        systemIcon: "flame.fill",
                        text: StepFormatters.caloriesDisplay(
                            steps: vm.summary.steps,
                            weightKg: vm.currentWeightKg
                        ),
                        tint: palette.flame,
                        glow: vm.heroReached
                    )
                    .accessibilityIdentifier("calories_stat_pill")
                } else {
                    StatPillView(
                        systemIcon: "chart.line.uptrend.xyaxis",
                        text: "\(StepFormatters.formatSteps(vm.summary.avg ?? 0)) / day",
                        tint: palette.stepsDay,
                        glow: vm.heroReached
                    )
                    .accessibilityIdentifier("avg_stat_pill")
                }
            }
            .padding(.top, 4)

            // Daily Goal + Streak pill
            if vm.goal > 0 {
                HStack(spacing: 8) {
                    Button {
                        navigate(.dailyGoals)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "target")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(palette.special)
                            Text(StepFormatters.stepsFormatted(vm.goal))
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(palette.special)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(palette.special.opacity(0.5))
                        }
                    }
                    .buttonStyle(.plain)
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 0.6).onEnded { _ in
                            vm.showDailyGoalHelp = true
                        }
                    )
                    .accessibilityIdentifier("daily_goal_pill")

                    if vm.isTodayView && vm.streakCount > 1 {
                        HStack(spacing: 5) {
                            Image(systemName: vm.heroReached ? "star.fill" : "star")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(palette.special)
                            Text(StepFormatters.daysWithCount(vm.streakCount))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(palette.special)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(palette.special.opacity(0.16))
                        .clipShape(Capsule())
                        .accessibilityIdentifier("streak_badge")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(palette.muted)
                .clipShape(Capsule())
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
    }

    private var viewHeaderTitle: String {
        if let d = vm.pickedDay {
            if d == vm.today { return "Today" }
            return StepFormatters.formatDate(d, pattern: vm.dateFormatString)
        }
        return vm.summary.header
    }

    // MARK: - Chart Panel

    private var chartPanel: some View {
        PanelView {
            VStack(spacing: 10) {
                HStack {
                    let options: [(ChartView, String)] = {
                        var list: [(ChartView, String)] = []
                        if vm.hourlyEnabled {
                            list.append((.hourly, "Hourly"))
                        }
                        list.append((.daily, "Daily"))
                        list.append((.monthly, "Monthly"))
                        return list
                    }()
                    PillSelectorView(
                        options: options,
                        selected: (!vm.hourlyEnabled && vm.chartView == .hourly) ? .daily : vm.chartView,
                        onSelect: { view in vm.setChartView(view) }
                    )
                    Spacer()
                    if vm.hourlyMode {
                        Button {
                            vm.toggleChartLine()
                        } label: {
                            Image(systemName: vm.chartLine ? "chart.bar.fill" : "chart.xyaxis.line")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(palette.onSurface)
                                .frame(width: 34, height: 34)
                                .background(palette.muted)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("chart_mode_toggle")
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 10)

                Text(chartSubtitle)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(palette.accent)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)

                chartContent
                    .frame(height: 190)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
            }
        }
    }

    private var chartSubtitle: String {
        if vm.hourlyMode {
            if vm.isDayView {
                if let d = vm.pickedDay {
                    return d == vm.today ? "Today" : StepFormatters.formatDate(d, pattern: vm.dateFormatString)
                }
                return "Today"
            }
            if let avg = vm.hourlyAverage, avg.excluded > 0 {
                return "Hourly average (\(avg.included) of \(StepFormatters.daysWithCount(avg.days)))"
            }
            return "Hourly average"
        }
        if vm.chartView == .monthly, let m = vm.monthlyChart {
            return m.header
        }
        if vm.chartData.weekdayAverages || vm.effectivePickedDay != nil {
            return "\(vm.chartData.header) · \(vm.chartData.range)"
        }
        return vm.chartData.header
    }

    @ViewBuilder
    private var chartContent: some View {
        if vm.hourlyMode {
            if vm.isDayView {
                if let day = vm.hourlyDay, day.hasData, !day.beforeEra {
                    if vm.chartLine {
                        HourlyDayLineChartView(day: day, goal: vm.goal)
                    } else {
                        HourlyDayBarChartView(day: day, goal: vm.goal)
                    }
                } else {
                    Text("No hourly data for this day")
                        .font(.system(size: 13))
                        .foregroundColor(palette.accent)
                        .multilineTextAlignment(.center)
                }
            } else if let avg = vm.hourlyAverage, avg.included > 0 {
                let syntheticDay = HourlyDay(
                    date: "avg",
                    slots: [],
                    adjustments: [],
                    points: avg.points,
                    untimed: 0,
                    partial: false,
                    hasData: true,
                    startMinute: 0,
                    endMinute: 24 * 60,
                    total: avg.points.last?.value ?? 0,
                    dbTotal: 0
                )
                if vm.chartLine {
                    HourlyDayLineChartView(day: syntheticDay, goal: 0)
                } else {
                    HourlyDayBarChartView(day: syntheticDay, goal: 0)
                }
            } else {
                Text("Not enough hourly data to draw an average chart for this range")
                    .font(.system(size: 13))
                    .foregroundColor(palette.accent)
                    .multilineTextAlignment(.center)
            }
        } else if vm.chartView == .monthly, let monthly = vm.monthlyChart {
            StepsBarChartView(
                values: vm.monthlyValues,
                labels: monthly.labels,
                goal: vm.goal,
                selectedIndex: vm.monthlyHighlightMonth != nil ? vm.monthlyHighlightIndex : nil,
                boldIndex: vm.monthlyHighlightIndex,
                onBarClick: { idx in vm.handleBarClick(index: idx) }
            )
        } else {
            StepsBarChartView(
                values: vm.chartData.values,
                labels: vm.chartData.labels,
                goal: vm.goal,
                selectedIndex: vm.pickedDay.flatMap { p in vm.chartData.dates.firstIndex(of: p) },
                boldIndex: vm.isDayView ? vm.chartData.dates.firstIndex(of: vm.pickedDay ?? vm.today) : nil,
                onBarClick: { idx in vm.handleBarClick(index: idx) }
            )
        }
    }

    // MARK: - Calendar Panel

    private var calendarPanel: some View {
        PanelView {
            MonthCalendarView(
                selectedDate: vm.selectedDate,
                minDate: vm.minDate,
                maxDate: vm.today,
                firstDayOfWeek: DayOfWeek.fromCalendarDay(vm.firstDayOfWeek),
                heat: vm.heat,
                laps: vm.lapDays,
                streak: vm.streakDays,
                onSelect: { date in vm.pickCalendarDay(date) },
                onMonthClick: { y, m in vm.openMonthOverview(year: y, month: m) }
            )
            .padding(12)
        }
    }

    // MARK: - Pause FAB

    private var pauseFAB: some View {
        Group {
            if vm.paused {
                HStack(spacing: 8) {
                    Button {
                        vm.togglePause()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 16, weight: .bold))
                            Text("Resume")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        .foregroundColor(palette.background)
                        .padding(.horizontal, 18)
                        .frame(height: 54)
                        .background(palette.special)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pause_resume_fab")

                    Button {
                        vm.showPauseSheet = true
                    } label: {
                        Image(systemName: "clock")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 48, height: 48)
                            .background(palette.dialogSurface)
                            .clipShape(Circle())
                            .shadow(color: .black.opacity(0.16), radius: 6, y: 2)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("pause_timed_fab")
                }
            } else {
                Button {
                    vm.togglePause()
                } label: {
                    ZStack {
                        Circle()
                            .fill(palette.onSurface)
                            .frame(width: 56, height: 56)
                            .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
                        Image(systemName: "pause.fill")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundColor(palette.background)
                    }
                }
                .buttonStyle(.plain)
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.55).onEnded { _ in
                        vm.showPauseSheet = true
                    }
                )
                .accessibilityLabel("Pause")
                .accessibilityIdentifier("pause_resume_fab")
            }
        }
    }

    // MARK: - Edit Steps Sheet

    private var editStepsSheet: some View {
        let dialogDate: String = {
            if vm.selectedDate == vm.today { return "Today" }
            return StepFormatters.dateString(from: vm.selectedDate)
        }()
        return NumberInputDialogView(
            title: "Adjust Step Count: \(dialogDate)",
            initialText: editStepsInitial,
            isValid: { input in
                if let n = Int(input.trimmingCharacters(in: .whitespaces)), n >= 0 {
                    return true
                }
                return false
            },
            onConfirm: { input in
                vm.showEditStepsDialog = false
                if let n = Int(input.trimmingCharacters(in: .whitespaces)), n >= 0 {
                    vm.requestStepEdit(newSteps: n)
                } else {
                    vm.showToast("Please enter a valid number", success: false)
                }
            },
            onDismiss: {
                vm.showEditStepsDialog = false
            }
        )
        .presentationDetents([.medium])
        .presentationBackground(.clear)
    }

    // MARK: - Pause Step Counting Sheet

    private var pauseStepCountingSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pause step counting")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(palette.onSurface)

            VStack(spacing: 0) {
                pauseOptionRow(title: "30 minutes", icon: "clock") {
                    vm.pauseForMinutes(30)
                }
                Divider().opacity(0.4)
                pauseOptionRow(title: "1 hour", icon: "clock") {
                    vm.pauseForMinutes(60)
                }
                Divider().opacity(0.4)
                pauseOptionRow(title: "2 hours", icon: "clock") {
                    vm.pauseForMinutes(120)
                }
                Divider().opacity(0.4)
                pauseOptionRow(title: "Custom time", icon: "timer") {
                    vm.showPauseSheet = false
                    showPauseTimePicker = true
                }
                Divider().opacity(0.4)
                pauseOptionRow(title: "Until I resume", icon: "pause.circle") {
                    vm.pauseIndefinitely()
                }
            }
            .background(palette.muted)
            .clipShape(RoundedRectangle(cornerRadius: 18))

            SecondaryButtonView("Cancel") {
                vm.showPauseSheet = false
            }
        }
        .padding(22)
        .presentationDetents([.medium])
        .presentationBackground(palette.dialogSurface)
        .sheet(isPresented: $showPauseTimePicker) {
            customPauseTimeSheet
        }
    }

    private func pauseOptionRow(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: icon)
                    .foregroundColor(palette.accent)
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(palette.onSurface)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(palette.accent.opacity(0.5))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
    }

    private var customPauseTimeSheet: some View {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        let base = Calendar.current.date(from: DateComponents(hour: customPauseHour, minute: customPauseMinute)) ?? Date()
        return VStack(spacing: 16) {
            Text("Resume at time")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(palette.onSurface)
            DatePicker("Resume time", selection: Binding(
                get: { base },
                set: { newDate in
                    let comps = Calendar.current.dateComponents([.hour, .minute], from: newDate)
                    customPauseHour = comps.hour ?? 12
                    customPauseMinute = comps.minute ?? 30
                }
            ), displayedComponents: .hourAndMinute)
            .labelsHidden()
            .datePickerStyle(.wheel)
            HStack(spacing: 12) {
                SecondaryButtonView("Cancel") { showPauseTimePicker = false }
                PrimaryButtonView("Pause") {
                    showPauseTimePicker = false
                    vm.pauseUntil(hour: customPauseHour, minute: customPauseMinute)
                }
            }
        }
        .padding(22)
        .presentationDetents([.medium])
        .presentationBackground(palette.dialogSurface)
    }

    // MARK: - Filter Picker Sheet

    private var filterPickerSheet: some View {
        FilterPickerSheet(
            initial: vm.filters,
            onApply: { nf in
                showMonthPicker = false
                vm.applyFilterVisibility(nf)
            },
            onDismiss: { showMonthPicker = false }
        )
        .presentationDetents([.medium])
        .presentationBackground(palette.dialogSurface)
    }
}

private struct FilterPickerSheet: View {
    @Environment(\.stepsyPalette) private var palette
    let initial: FilterVisibility
    let onApply: (FilterVisibility) -> Void
    let onDismiss: () -> Void
    @State private var yearsOn: Bool
    @State private var rangesOn: Set<StepRange>

    init(initial: FilterVisibility, onApply: @escaping (FilterVisibility) -> Void, onDismiss: @escaping () -> Void) {
        self.initial = initial
        self.onApply = onApply
        self.onDismiss = onDismiss
        self._yearsOn = State(initialValue: initial.years)
        self._rangesOn = State(initialValue: initial.ranges)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Visible filters")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(palette.onSurface)

            FlowLayoutView(spacing: 8) {
                FilterChipLabelView("Today", isSelected: true, action: nil)
                ForEach(StepRange.allCases.filter { $0 != .today }, id: \.self) { r in
                    FilterChipLabelView(r.label, isSelected: rangesOn.contains(r)) {
                        if rangesOn.contains(r) {
                            rangesOn.remove(r)
                        } else {
                            rangesOn.insert(r)
                        }
                    }
                }
                FilterChipLabelView("Year totals", isSelected: yearsOn) {
                    yearsOn.toggle()
                }
            }

            Spacer()
            HStack(spacing: 12) {
                SecondaryButtonView("Cancel", action: onDismiss)
                PrimaryButtonView("OK") {
                    onApply(FilterVisibility(years: yearsOn, ranges: rangesOn))
                }
                .accessibilityIdentifier("apply_filters_button")
            }
        }
        .padding(22)
    }
}

public struct FlowLayoutView: Layout {
    public var spacing: CGFloat = 8

    public init(spacing: CGFloat = 8) {
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 360
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxWidth && x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

private extension HomeViewModel {
    var currentStepLengthCm: Float {
        AppEnvironmentHolder.shared?.preferences.stepLength ?? 74.7
    }
    var currentWeightKg: Float {
        AppEnvironmentHolder.shared?.preferences.weight ?? 70.0
    }
    var currentUnitSystem: UnitSystem {
        AppEnvironmentHolder.shared?.preferences.unitSystem ?? .metric
    }
    var dateFormatString: String {
        AppEnvironmentHolder.shared?.preferences.dateFormatString ?? "yyyy-MM-dd"
    }
    var firstDayOfWeek: Int {
        AppEnvironmentHolder.shared?.preferences.firstDayOfWeek ?? 2
    }
}

public final class AppEnvironmentHolder {
    public static var shared: AppEnvironment?
}

private extension HomeViewModel {
    var monthlyHighlightMonth: YearMonth? {
        if let p = pickedDay { return YearMonth(date: p) }
        if case .month(let y, let m) = selection { return YearMonth(year: y, month: m) }
        return nil
    }
}
