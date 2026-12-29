// SPDX-License-Identifier: GPL-3.0-only
// Components/StepsyCharts.swift - HeroProgressBar, StepsBarChart, DayBarChart, DayLineChart, DayPartsPanel, MonthCalendarView.

import SwiftUI
import StepsyCore

// MARK: - Hero Progress Bar (10-lap strata matching HeroBar.kt)

public struct HeroProgressBarView: View {
    @Environment(\.stepsyPalette) private var palette
    public let progress: Float
    public let height: CGFloat
    @State private var animatedProgress: Float = 0

    public init(progress: Float, height: CGFloat = 20) {
        self.progress = max(0, min(10, progress))
        self.height = height
    }

    public var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let r = h / 2
            let fullRect = CGRect(origin: .zero, size: size)
            let bedPath = Path(roundedRect: fullRect, cornerRadius: r)
            context.fill(bedPath, with: .color(palette.muted))

            let v = min(10, max(0, animatedProgress))
            let full = Int(v)
            let part = v - Float(full)
            let lead = part > 0.002 && full < 10
            let tipA = lead ? min(1, max(0, (part - 0.002) / 0.03)) : 1.0

            for k in 0..<full {
                drawLap(&context, lap: k, rect: fullRect, radius: r, size: size, alpha: 1.0)
            }

            var tipX = w
            if lead {
                let lw = max(w * CGFloat(part), h)
                let lapRect = CGRect(x: 0, y: 0, width: lw, height: h)
                drawLap(&context, lap: full, rect: lapRect, radius: r, size: size, alpha: CGFloat(tipA))
                tipX = lw
            }

            let e = min(1, max(0, (v - 1) / 9.0))
            let depth = e * (2 - e)
            if depth > 0.001 {
                let y = h * 0.24
                var hairline = Path()
                hairline.move(to: CGPoint(x: h / 2, y: y))
                hairline.addLine(to: CGPoint(x: w - h / 2, y: y))
                context.stroke(
                    hairline,
                    with: .color(palette.lapSheen.opacity(Double(0.40 * depth))),
                    style: StrokeStyle(lineWidth: max(1, h * 0.05), lineCap: .round)
                )
            }

            if lead {
                drawKnob(&context, lap: full, x: tipX - h / 2, h: h, alpha: tipA, depth: depth)
            } else if full >= 1 {
                drawKnob(&context, lap: full - 1, x: w - h / 2, h: h, alpha: 1.0, depth: depth)
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
        .onAppear { animatedProgress = progress }
        .onChange(of: progress) { newVal in
            withAnimation(.easeInOut(duration: 0.6)) {
                animatedProgress = newVal
            }
        }
    }

    private func drawLap(_ ctx: inout GraphicsContext, lap: Int, rect: CGRect, radius: CGFloat, size: CGSize, alpha: Float) {
        let baseColor = palette.lapColor(forLap: lap)
        let path = Path(roundedRect: rect, cornerRadius: radius)
        if lap == 0 {
            let gradient = Gradient(colors: [baseColor.opacity(0.5), baseColor])
            ctx.opacity = Double(alpha)
            ctx.fill(path, with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
            ctx.opacity = 1.0
        } else {
            let lifted = min(1.0, 0.12 + Double(lap) * 0.05)
            let topCol = baseColor.opacity(0.18)
            ctx.opacity = Double(alpha)
            ctx.fill(path, with: .linearGradient(
                Gradient(colors: [topCol, baseColor, palette.lapSheen.opacity(lifted)]),
                startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: 0)
            ))
            ctx.opacity = 1.0
        }
    }

    private func drawKnob(_ ctx: inout GraphicsContext, lap: Int, x: CGFloat, h: CGFloat, alpha: Float, depth: Float) {
        let center = CGPoint(x: x, y: h / 2)
        let r = h * 0.9
        let base = palette.lapColor(forLap: lap)
        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
        ctx.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(
                Gradient(colors: [base.opacity(Double(0.35 * alpha)), .clear]),
                center: center,
                startRadius: 0,
                endRadius: r
            )
        )
        let sa = 0.32 * depth * alpha
        if sa > 0.002 {
            let sr = h * 0.62
            let sRect = CGRect(x: center.x - sr, y: center.y - sr, width: sr * 2, height: sr * 2)
            ctx.fill(
                Path(ellipseIn: sRect),
                with: .radialGradient(
                    Gradient(colors: [palette.lapSheen.opacity(Double(sa)), .clear]),
                    center: center,
                    startRadius: 0,
                    endRadius: sr
                )
            )
        }
    }
}

// MARK: - Steps Bar Chart

public struct StepsBarChartView: View {
    @Environment(\.stepsyPalette) private var palette
    public let values: [Int]
    public let labels: [String]
    public let goal: Int
    public let selectedIndex: Int?
    public let boldIndex: Int?
    public let showValues: Bool
    public let onBarClick: ((Int) -> Void)?

    public init(
        values: [Int],
        labels: [String],
        goal: Int = 0,
        selectedIndex: Int? = nil,
        boldIndex: Int? = nil,
        showValues: Bool = false,
        onBarClick: ((Int) -> Void)? = nil
    ) {
        self.values = values
        self.labels = labels
        self.goal = goal
        self.selectedIndex = selectedIndex
        self.boldIndex = boldIndex
        self.showValues = showValues
        self.onBarClick = onBarClick
    }

    public var body: some View {
        let maxVal = max(max(values.max() ?? 1, goal), 1)
        let avg = values.isEmpty ? 0 : values.reduce(0, +) / values.count
        GeometryReader { geo in
            let chartHeight = max(40, geo.size.height - 26)
            let count = max(1, values.count)
            let barSpacing: CGFloat = count > 16 ? 3 : 8
            VStack(spacing: 6) {
                ZStack(alignment: .bottom) {
                    if goal > 0 && goal <= maxVal {
                        let goalY = chartHeight * (1 - CGFloat(goal) / CGFloat(maxVal))
                        Rectangle()
                            .fill(palette.special.opacity(0.45))
                            .frame(height: 1.5)
                            .offset(y: -goalY)
                    }
                    if avg > 0 && avg < maxVal {
                        let avgY = chartHeight * (1 - CGFloat(avg) / CGFloat(maxVal))
                        Rectangle()
                            .fill(palette.accent.opacity(0.25))
                            .frame(height: 1)
                            .offset(y: -avgY)
                    }
                    HStack(alignment: .bottom, spacing: barSpacing) {
                        ForEach(Array(values.enumerated()), id: \.offset) { idx, val in
                            let frac = max(0.02, CGFloat(val) / CGFloat(maxVal))
                            let isSel = selectedIndex == idx
                            let isBold = boldIndex == idx
                            VStack(spacing: 4) {
                                if showValues && count <= 14 {
                                    Text(StepFormatters.formatShortStepsDecimal(Int64(val)))
                                        .font(.system(size: 9, weight: .medium))
                                        .foregroundColor(palette.accent)
                                        .lineLimit(1)
                                }
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(barColor(idx: idx, isSelected: isSel, isBold: isBold))
                                    .frame(height: max(4, chartHeight * frac))
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                onBarClick?(idx)
                            }
                        }
                    }
                    .frame(height: chartHeight, alignment: .bottom)
                }
                .frame(height: chartHeight)

                HStack(spacing: barSpacing) {
                    ForEach(Array(labels.prefix(count).enumerated()), id: \.offset) { idx, lbl in
                        Text(lbl)
                            .font(.system(size: count > 16 ? 8 : 10, weight: (idx == selectedIndex || idx == boldIndex) ? .bold : .medium))
                            .foregroundColor((idx == selectedIndex || idx == boldIndex) ? palette.onSurface : palette.accent)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func barColor(idx: Int, isSelected: Bool, isBold: Bool) -> Color {
        if isSelected { return palette.special }
        if isBold { return palette.onSurface }
        let val = idx < values.count ? values[idx] : 0
        if goal > 0 && val >= goal {
            return palette.onSurface.opacity(0.85)
        }
        return palette.accent.opacity(0.55)
    }
}

// MARK: - Hourly Day Bar Chart

public struct HourlyDayBarChartView: View {
    @Environment(\.stepsyPalette) private var palette
    public let day: HourlyDay
    public let goal: Int

    public init(day: HourlyDay, goal: Int) {
        self.day = day
        self.goal = goal
    }

    public var body: some View {
        let points = day.points
        let maxVal = max(points.map { $0.value }.max() ?? 1, goal, 1)
        let deltaPoints = zip(points, points.dropFirst()).map { max(0, $1.value - $0.value) }
        VStack(spacing: 6) {
            GeometryReader { geo in
                let h = geo.size.height
                let count = max(1, deltaPoints.count)
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(0..<count, id: \.self) { idx in
                        let val = idx < deltaPoints.count ? deltaPoints[idx] : 0
                        let frac = CGFloat(val) / CGFloat(maxVal)
                        let minute = idx < points.count ? points[idx].minute : 0
                        let hour = minute / 60
                        let isActiveHour = day.date == StepFormatters.dateString(from: Date()) && hour % 2 == 0
                        RoundedRectangle(cornerRadius: 2)
                            .fill(val > 0 ? (goal > 0 && points[max(0, min(points.count - 1, idx + 1))].value >= goal ? palette.onSurface : palette.accent.opacity(0.85)) : palette.muted)
                            .frame(height: max(2, h * frac))
                            .overlay(alignment: .top) {
                                if isActiveHour && val > 0 {
                                    Capsule()
                                        .fill(palette.special.opacity(0.5))
                                        .frame(height: 2)
                                }
                            }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            HStack {
                Text("00:00")
                Spacer()
                Text("06:00")
                Spacer()
                Text("12:00")
                Spacer()
                Text("18:00")
                Spacer()
                Text("24:00")
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundColor(palette.accent)
        }
    }
}

// MARK: - Hourly Day Line Chart

public struct HourlyDayLineChartView: View {
    @Environment(\.stepsyPalette) private var palette
    public let day: HourlyDay
    public let goal: Int

    public init(day: HourlyDay, goal: Int) {
        self.day = day
        self.goal = goal
    }

    public var body: some View {
        let points = day.points
        let maxVal = max(points.map { $0.value }.max() ?? 1, goal, 1)
        VStack(spacing: 6) {
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let maxMinute = max(1, day.endMinute)
                let startMinute = min(day.startMinute, day.endMinute)
                let spanMinutes = max(1, maxMinute - startMinute)
                let plottable = points.filter { $0.minute >= startMinute && $0.minute <= maxMinute }
                guard plottable.count >= 2 else { return }

                func xPos(_ minute: Int) -> CGFloat {
                    CGFloat(minute - startMinute) / CGFloat(spanMinutes) * w
                }
                func yPos(_ value: Int) -> CGFloat {
                    h - (CGFloat(value) / CGFloat(maxVal)) * (h - 10) - 4
                }

                if goal > 0 && goal <= maxVal {
                    let gy = yPos(goal)
                    var goalPath = Path()
                    goalPath.move(to: CGPoint(x: 0, y: gy))
                    goalPath.addLine(to: CGPoint(x: w, y: gy))
                    context.stroke(goalPath, with: .color(palette.special.opacity(0.45)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                }

                var line = Path()
                var area = Path()
                let firstPt = plottable[0]
                line.move(to: CGPoint(x: xPos(firstPt.minute), y: yPos(firstPt.value)))
                area.move(to: CGPoint(x: xPos(firstPt.minute), y: h))
                area.addLine(to: CGPoint(x: xPos(firstPt.minute), y: yPos(firstPt.value)))
                for pt in plottable.dropFirst() {
                    let p = CGPoint(x: xPos(pt.minute), y: yPos(pt.value))
                    line.addLine(to: p)
                    area.addLine(to: p)
                }
                area.addLine(to: CGPoint(x: xPos(plottable.last!.minute), y: h))
                area.closeSubpath()
                context.fill(area, with: .color(palette.accent.opacity(0.14)))
                context.stroke(line, with: .color(palette.onSurface), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))

                if let last = plottable.last {
                    let dot = CGRect(x: xPos(last.minute) - 4, y: yPos(last.value) - 4, width: 8, height: 8)
                    context.fill(Path(ellipseIn: dot), with: .color(palette.special))
                }
            }
            HStack {
                Text(StepFormatters.timeLabel(minuteOfDay: day.startMinute))
                Spacer()
                Text(StepFormatters.timeLabel(minuteOfDay: day.endMinute))
            }
            .font(.system(size: 10, weight: .medium))
            .foregroundColor(palette.accent)
        }
    }
}

// MARK: - Day Parts Panel (Matching DayPartsPanel.kt)

public struct DayPartsPanelView: View {
    @Environment(\.stepsyPalette) private var palette
    public let stats: DayPartStats?
    public let labels: [String]
    public let icons: [String]
    public let headline: String?
    public let detail: String?
    public let onHelp: (() -> Void)?

    private let displayOrder = [1, 2, 3, 0]

    public init(
        stats: DayPartStats?,
        labels: [String] = ["Night", "Morning", "Afternoon", "Evening"],
        icons: [String] = ["moon.stars.fill", "sunrise.fill", "sun.max.fill", "sunset.fill"],
        headline: String? = nil,
        detail: String? = nil,
        onHelp: (() -> Void)? = nil
    ) {
        self.stats = stats
        self.labels = labels
        self.icons = icons
        self.headline = headline
        self.detail = detail
        self.onHelp = onHelp
    }

    private var partColors: [Color] {
        [palette.goal, palette.special, palette.flame, palette.distance]
    }

    private var enough: Bool {
        guard let s = stats else { return false }
        return s.included >= 3 && s.included * 2 >= s.rowsInRange
    }

    public var body: some View {
        let helpApplies = stats != nil && (stats?.included ?? 0) < (stats?.rowsInRange ?? 0)
        PanelView {
            VStack(spacing: 8) {
                if let headline = headline {
                    Text(headline)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(palette.onSurface)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                }
                if let detail = detail {
                    Text(detail)
                        .font(.system(size: 13))
                        .foregroundColor(palette.onSurface.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
                if !enough {
                    Text("Not enough hourly data in this period to show when you walk")
                        .font(.system(size: 13))
                        .foregroundColor(palette.accent)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .frame(maxWidth: .infinity, minHeight: 116)
                } else if let s = stats {
                    HStack(spacing: 14) {
                        donutChart(stats: s)
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(displayOrder, id: \.self) { part in
                                HStack(spacing: 8) {
                                    Image(systemName: icons[part])
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundColor(partColors[part])
                                    Text(labels[part])
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(partColors[part])
                                    Spacer()
                                    Text("\(Int((s.share(part: part) * 100.0).rounded()))%")
                                        .font(StepsyTypography.mediumCount(15))
                                        .foregroundColor(partColors[part])
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .padding(.vertical, 4)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if helpApplies { onHelp?() }
        }
    }

    private func donutChart(stats: DayPartStats) -> some View {
        ZStack {
            Canvas { context, size in
                let strokeWidth: CGFloat = 18
                let inset = strokeWidth / 2
                let rect = CGRect(x: inset, y: inset, width: size.width - strokeWidth, height: size.height - strokeWidth)
                let track = Path(ellipseIn: rect)
                context.stroke(track, with: .color(palette.onSurface.opacity(0.08)), lineWidth: strokeWidth)
                var startAngle = Angle.degrees(-90)
                for part in displayOrder {
                    let fullDeg = Double(stats.share(part: part)) * 360.0
                    if fullDeg > 0.1 {
                        let endAngle = Angle.degrees(startAngle.degrees + fullDeg)
                        var arc = Path()
                        arc.addArc(center: CGPoint(x: size.width / 2, y: size.height / 2), radius: (size.width - strokeWidth) / 2, startAngle: startAngle, endAngle: endAngle, clockwise: false)
                        context.stroke(arc, with: .color(partColors[part]), style: StrokeStyle(lineWidth: strokeWidth, lineCap: .butt))
                    }
                    startAngle = Angle.degrees(startAngle.degrees + fullDeg)
                }
            }
            .frame(width: 116, height: 116)
            if let leader = stats.leader, leader >= 0 && leader < icons.count {
                Image(systemName: icons[leader])
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(palette.onSurface)
            }
        }
    }
}

// MARK: - Month Calendar (Matching MonthCalendar.kt)

public struct MonthCalendarView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.stepsyPalette) private var palette
    public let selectedDate: Date
    public let minDate: Date
    public let maxDate: Date
    public let firstDayOfWeek: DayOfWeek
    public let heat: [Date: Float]
    public let laps: [Date: Float]
    public let streak: Set<Date>
    public let showHeader: Bool
    public let outlineSelected: Bool
    public let onSelect: (Date) -> Void
    public let onMonthClick: ((Int, Int) -> Void)?

    @State private var displayedMonth: YearMonth

    public init(
        selectedDate: Date,
        minDate: Date,
        maxDate: Date,
        firstDayOfWeek: DayOfWeek,
        heat: [Date: Float] = [:],
        laps: [Date: Float] = [:],
        streak: Set<Date> = [],
        showHeader: Bool = true,
        outlineSelected: Bool = true,
        onSelect: @escaping (Date) -> Void,
        onMonthClick: ((Int, Int) -> Void)? = nil
    ) {
        self.selectedDate = selectedDate
        self.minDate = minDate
        self.maxDate = maxDate
        self.firstDayOfWeek = firstDayOfWeek
        self.heat = heat
        self.laps = laps
        self.streak = streak
        self.showHeader = showHeader
        self.outlineSelected = outlineSelected
        self.onSelect = onSelect
        self.onMonthClick = onMonthClick
        self._displayedMonth = State(initialValue: YearMonth(date: selectedDate))
    }

    private var minMonth: YearMonth { YearMonth(date: minDate) }
    private var maxMonth: YearMonth { YearMonth(date: maxDate) }
    private var monthCount: Int { maxM(1, maxMonth.ordinal - minMonth.ordinal + 1) }

    private func maxM(_ a: Int, _ b: Int) -> Int { a > b ? a : b }

    private func pageFor(_ date: Date) -> Int {
        let m = YearMonth(date: date)
        return max(0, min(monthCount - 1, m.ordinal - minMonth.ordinal))
    }

    public var body: some View {
        let currentPage = pageFor(displayedMonth.firstDay)
        let currentMonth = YearMonth(ordinal: minMonth.ordinal + currentPage)
        let grid = MonthCalendarBuilder.buildGrid(
            year: currentMonth.year,
            month: currentMonth.month,
            firstDayOfWeek: firstDayOfWeek,
            minDate: minDate,
            maxDate: maxDate,
            heat: heat,
            laps: laps,
            streak: streak
        )
        VStack(spacing: 6) {
            if showHeader {
                HStack {
                    if monthCount > 1 {
                        Button {
                            if currentPage > 0 {
                                displayedMonth = YearMonth(ordinal: minMonth.ordinal + currentPage - 1)
                            }
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(palette.onSurface.opacity(currentPage > 0 ? 1.0 : 0.25))
                                .frame(width: 44, height: 44)
                        }
                        .disabled(currentPage <= 0)
                        .accessibilityIdentifier("calendar_prev_month")
                    }
                    Spacer()
                    Button {
                        onMonthClick?(currentMonth.year, currentMonth.month)
                    } label: {
                        Text(StepFormatters.monthTitle(year: currentMonth.year, month: currentMonth.month))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 10)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("calendar_month_title")
                    Spacer()
                    if monthCount > 1 {
                        Button {
                            if currentPage < monthCount - 1 {
                                displayedMonth = YearMonth(ordinal: minMonth.ordinal + currentPage + 1)
                            }
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(palette.onSurface.opacity(currentPage < monthCount - 1 ? 1.0 : 0.25))
                                .frame(width: 44, height: 44)
                        }
                        .disabled(currentPage >= monthCount - 1)
                        .accessibilityIdentifier("calendar_next_month")
                    }
                }
            }

            // Weekday headers
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { offset in
                    Text(firstDayOfWeek.adding(days: offset).narrowName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(palette.onSurface.opacity(0.7))
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 4)

            // 6 row x 7 col grid
            let totalCells = 42
            let cells = grid.cells
            VStack(spacing: 4) {
                ForEach(0..<6, id: \.self) { week in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { wd in
                            let pos = week * 7 + wd - grid.leadingBlanks
                            ZStack {
                                if pos >= 0 && pos < cells.count {
                                    let cell = cells[pos]
                                    dayCell(cell: cell)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                        }
                    }
                }
            }
        }
        .onChange(of: selectedDate) { newDate in
            let target = pageFor(newDate)
            let cur = pageFor(displayedMonth.firstDay)
            if target != cur {
                displayedMonth = YearMonth(ordinal: minMonth.ordinal + target)
            }
        }
    }

    private func dayCell(cell: CalendarDayCell) -> some View {
        let isSelected = outlineSelected && cell.date == selectedDate
        let isMax = outlineSelected && cell.date == maxDate
        return Button {
            if cell.enabled {
                onSelect(cell.date)
            }
        } label: {
            ZStack {
                if cell.goalMet && cell.lapCount >= 2 {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(palette.washGradient(forLap: cell.lapCount - 1, dark: colorScheme == .dark))
                        .frame(width: 37, height: 37)
                } else {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(cellFill(cell))
                        .frame(width: 37, height: 37)
                }
                if isSelected {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(palette.onSurface, lineWidth: 1.5)
                        .frame(width: 37, height: 37)
                }
                Text("\(cell.day)")
                    .font(.system(size: 14, weight: (cell.goalMet || isMax || isSelected) ? .bold : .regular))
                    .foregroundColor((cell.goalMet ? palette.background : palette.onSurface).opacity(cell.enabled ? 1.0 : 0.30))
            }
            .overlay(alignment: .bottom) {
                if cell.inStreak {
                    VStack(spacing: 0) {
                        Capsule().fill(palette.special.opacity(0.22)).frame(width: 10, height: 3)
                        Capsule().fill(palette.special).frame(width: 6, height: 1.5)
                    }
                    .offset(y: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!cell.enabled)
        .accessibilityIdentifier("cal_day_\(StepFormatters.dateString(from: cell.date))")
    }

    private func cellFill(_ cell: CalendarDayCell) -> Color {
        if cell.goalMet { return palette.goal }
        if cell.heat > 0 {
            return palette.goal.opacity(0.06 + 0.32 * Double(cell.heat))
        }
        return Color.clear
    }
}
