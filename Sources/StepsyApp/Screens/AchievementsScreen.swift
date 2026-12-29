// SPDX-License-Identifier: GPL-3.0-only
// Screens/AchievementsScreen.swift - All-time records, top 3 days, milestone shelf, and detail popup.

import SwiftUI
import StepsyCore

public struct AchievementsScreen: View {
    @ObservedObject public var vm: AchievementsViewModel
    @Environment(\.stepsyPalette) private var palette
    public let initialMilestone: Int?
    public let onBack: () -> Void

    public init(vm: AchievementsViewModel, initialMilestone: Int? = nil, onBack: @escaping () -> Void) {
        self.vm = vm
        self.initialMilestone = initialMilestone
        self.onBack = onBack
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                if vm.isEmptyOrNoData {
                    PanelView {
                        Text(vm.emptyMessage)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(palette.accent)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 32)
                    }
                } else {
                    recordsHero
                    if !vm.top3Days.isEmpty {
                        SectionLabelView("Top 3 days", topPadding: 12)
                        PanelView {
                            VStack(spacing: 0) {
                                ForEach(Array(vm.top3Days.enumerated()), id: \.offset) { idx, day in
                                    if idx > 0 {
                                        Divider().opacity(0.4).padding(.leading, 48)
                                    }
                                    topDayRow(index: idx, record: day)
                                }
                            }
                        }
                    }

                    SectionLabelView("Records", topPadding: 12)
                    PanelView {
                        VStack(spacing: 0) {
                            ForEach(Array(vm.recordsList.enumerated()), id: \.offset) { idx, stat in
                                if idx > 0 {
                                    Divider().opacity(0.4).padding(.leading, 16)
                                }
                                recordRow(stat)
                            }
                        }
                    }
                }

                // Milestones shelf header + bell toggle
                HStack {
                    SectionLabelView(
                        "Milestones: \(vm.milestones.count) / \(StepFormatters.milestones.count)",
                        topPadding: 10
                    )
                    Spacer()
                    Button {
                        vm.toggleMilestoneNotifications()
                    } label: {
                        Image(systemName: vm.milestoneNotificationsEnabled ? "bell.fill" : "bell.slash")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(palette.onSurface.opacity(vm.milestoneNotificationsEnabled ? 1.0 : 0.4))
                            .frame(width: 44, height: 44)
                            .background(palette.muted)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Toggle milestone notifications")
                    .accessibilityIdentifier("milestone_bell_button")
                }

                PanelView {
                    VStack(spacing: 14) {
                        if let next = vm.nextMilestoneInfo {
                            nextMilestoneBlock(info: next)
                            if !vm.milestones.isEmpty {
                                Divider().opacity(0.4)
                            }
                        }
                        if vm.milestones.isEmpty {
                            Text("No milestones reached yet. Keep walking!")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(palette.accent)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 20)
                        } else {
                            milestoneShelf
                        }
                    }
                    .padding(14)
                }

                Spacer().frame(height: 32)
            }
            .padding(.horizontal, 16)
        }
        .background(palette.background.ignoresSafeArea())
        .safeAreaInset(edge: .top) {
            ScreenHeaderView(title: "Achievements", onBack: onBack)
                .background(palette.background)
        }
        .onAppear {
            vm.load(initialMilestone: initialMilestone)
        }
        .sheet(isPresented: Binding(
            get: { vm.openMilestoneId != nil },
            set: { if !$0 { vm.openMilestoneId = nil } }
        )) {
            if let id = vm.openMilestoneId,
               let m = vm.milestones.first(where: { $0.milestone == id }) {
                milestoneDetailSheet(m)
                    .presentationDetents([.medium])
                    .stepsyPresentationBackground(palette.dialogSurface)
            }
        }
    }

    private var recordsHero: some View {
        VStack(spacing: 8) {
            if let fd = vm.firstDate {
                EyebrowView("All time · Since \(formatDate(fd))")
            } else {
                EyebrowView("All time")
            }
            CountTextView(vm.totalSteps, fontSize: 48, color: palette.onSurface)
            Text(StepFormatters.stepsWord(vm.totalSteps).uppercased())
                .font(.system(size: 12, weight: .semibold))
                .tracking(2.0)
                .foregroundColor(palette.accent)
            HStack(spacing: 10) {
                StatPillView(
                    systemIcon: "figure.walk",
                    text: StepFormatters.distanceDisplay(
                        steps: vm.totalSteps,
                        stepLengthCm: AppEnvironmentHolder.shared?.preferences.stepLength ?? 74.7,
                        system: AppEnvironmentHolder.shared?.preferences.unitSystem ?? .metric
                    ),
                    tint: palette.distance
                )
                StatPillView(
                    systemIcon: "chart.line.uptrend.xyaxis",
                    text: "\(StepFormatters.formatSteps(vm.avgStepsPerDay)) / day",
                    tint: palette.stepsDay
                )
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 10)
    }

    private func topDayRow(index: Int, record: DayRecord) -> some View {
        let ranks = ["I", "II", "III"]
        let rank = index < ranks.count ? ranks[index] : "\(index + 1)"
        let maxSteps = max(1, vm.top3Days.first?.steps ?? 1)
        let fraction = max(0.05, CGFloat(record.steps) / CGFloat(maxSteps))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Text(rank)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(index == 0 ? palette.background : palette.accent)
                    .frame(width: 28, height: 28)
                    .background(index == 0 ? palette.onSurface : palette.onSurface.opacity(index == 1 ? 0.14 : 0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(formatDate(record.date))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(palette.onSurface)
                    Text(StepFormatters.distanceDisplay(
                        steps: record.steps,
                        stepLengthCm: AppEnvironmentHolder.shared?.preferences.stepLength ?? 74.7,
                        system: AppEnvironmentHolder.shared?.preferences.unitSystem ?? .metric
                    ))
                    .font(.system(size: 13))
                    .foregroundColor(palette.accent)
                }
                Spacer()
                Text(StepFormatters.formatSteps(record.steps))
                    .font(StepsyTypography.mediumCount(20))
                    .foregroundColor(palette.onSurface)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.onSurface.opacity(0.08))
                    Capsule()
                        .fill(index == 0 ? palette.goal : palette.goal.opacity(0.55))
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 4)
            .padding(.leading, 40)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func recordRow(_ stat: (label: String, value: Int?, unit: String, detail: String?, note: String)) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(stat.label)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(palette.onSurface)
                if let detail = stat.detail, !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 12))
                        .foregroundColor(palette.accent)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let v = stat.value {
                    Text(StepFormatters.formatSteps(v))
                        .font(StepsyTypography.mediumCount(20))
                        .foregroundColor(palette.onSurface)
                    Text(stat.unit)
                        .font(.system(size: 12))
                        .foregroundColor(palette.accent)
                } else {
                    Text(stat.note)
                        .font(.system(size: 13))
                        .foregroundColor(palette.accent)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func nextMilestoneBlock(info: (next: Int, prev: Int, remaining: Int, progress: Float)) -> some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                EyebrowView("Next badge")
                Text("\(StepFormatters.stepsFormatted(info.remaining)) to go")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(palette.onSurface)
                HeroProgressBarView(progress: info.progress, height: 16)
                    .padding(.top, 4)
            }
            VStack(spacing: 4) {
                Image(systemName: "medal")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(palette.onSurface.opacity(0.4))
                Text(StepFormatters.formatShortSteps(Int64(info.next)))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(palette.accent)
            }
            .frame(width: 64, height: 72)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(palette.onSurface.opacity(0.3), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            )
        }
    }

    private var milestoneShelf: some View {
        let items = vm.milestones
        let rows = stride(from: 0, to: items.count, by: 4).map { Array(items[$0..<min($0 + 4, items.count)]) }
        return VStack(spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, m in
                        Button {
                            vm.openMilestoneId = m.milestone
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                VStack(spacing: 4) {
                                    Text(StepFormatters.milestoneBadge(m.milestone))
                                        .font(.system(size: 26))
                                    Text(StepFormatters.formatShortSteps(Int64(m.milestone)))
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(palette.onSurface)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 78)
                                .background(palette.onSurface.opacity(0.06))
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(m.isNew ? palette.primary : Color.clear, lineWidth: 2)
                                )
                                if m.isNew {
                                    Circle()
                                        .fill(palette.special)
                                        .frame(width: 13, height: 13)
                                        .offset(x: 3, y: -3)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("milestone_tile_\(m.milestone)")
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

    private func milestoneDetailSheet(_ m: MilestoneAchievement) -> some View {
        VStack(spacing: 14) {
            Text(StepFormatters.milestoneBadge(m.milestone))
                .font(.system(size: 56))
                .padding(.top, 12)
            CountTextView(m.milestone, fontSize: 42, color: palette.onSurface)
            Text(StepFormatters.stepsWord(m.milestone).uppercased())
                .font(.system(size: 12, weight: .semibold))
                .tracking(2.0)
                .foregroundColor(palette.accent)

            HStack(spacing: 12) {
                VStack(spacing: 3) {
                    Text(vm.milestoneDistanceText(m.milestone))
                        .font(.system(size: 15, weight: .semibold))
                    Text("DISTANCE")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(palette.accent)
                }
                .frame(maxWidth: .infinity)
                Divider().frame(height: 30)
                VStack(spacing: 3) {
                    Text(formatDate(m.date))
                        .font(.system(size: 15, weight: .semibold))
                    Text("ACHIEVED")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(palette.accent)
                }
                .frame(maxWidth: .infinity)
                if let days = vm.milestoneDaysTaken(m.date) {
                    Divider().frame(height: 30)
                    VStack(spacing: 3) {
                        Text(StepFormatters.daysWithCount(days))
                            .font(.system(size: 15, weight: .semibold))
                        Text("TIME TAKEN")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(palette.accent)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 10)
            .background(palette.muted)
            .clipShape(RoundedRectangle(cornerRadius: 18))

            PrimaryButtonView("OK") {
                vm.openMilestoneId = nil
            }
        }
        .padding(22)
    }

    private func formatDate(_ iso: String) -> String {
        guard let d = StepFormatters.parseDate(iso) else { return iso }
        return StepFormatters.formatDate(d, pattern: AppEnvironmentHolder.shared?.preferences.dateFormatString ?? "yyyy-MM-dd")
    }
}
