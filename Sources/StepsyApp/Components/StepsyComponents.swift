// SPDX-License-Identifier: GPL-3.0-only
// Components/StepsyComponents.swift - Shared Cards, Headers, Dialogs, Selectors, Setting Rows, and Toasts.

import SwiftUI
import StepsyCore

public struct ScreenHeaderView<Trailing: View>: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let onBack: () -> Void
    public let trailing: Trailing

    public init(title: String, onBack: @escaping () -> Void, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.onBack = onBack
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 12) {
            CircleIconButtonView(accessibilityLabel: "Back", action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(palette.onSurface)
            }
            .accessibilityIdentifier("screen_back_button")
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(palette.onSurface)
            Spacer()
            trailing
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
    }
}

public extension ScreenHeaderView where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void) {
        self.init(title: title, onBack: onBack, trailing: { EmptyView() })
    }
}

public struct CircleIconButtonView<Content: View>: View {
    @Environment(\.stepsyPalette) private var palette
    public let accessibilityLabel: String
    public let action: () -> Void
    public let content: Content

    public init(accessibilityLabel: String, action: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.accessibilityLabel = accessibilityLabel
        self.action = action
        self.content = content()
    }

    public var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(palette.muted)
                    .frame(width: 40, height: 40)
                content
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}

public struct PanelView<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.stepsyPalette) private var palette
    public let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        let bg = colorScheme == .dark ? Color(hex: 0x171717) : Color(hex: 0xF7F7F7)
        content
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

public struct SectionLabelView: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let topPadding: CGFloat

    public init(_ title: String, topPadding: CGFloat = 20) {
        self.title = title
        self.topPadding = topPadding
    }

    public var body: some View {
        Text(title.uppercased())
            .font(.system(size: 12, weight: .semibold))
            .tracking(1.6)
            .foregroundColor(palette.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, topPadding)
            .padding(.bottom, 8)
            .padding(.horizontal, 6)
    }
}

public struct EyebrowView: View {
    @Environment(\.stepsyPalette) private var palette
    public let text: String
    public let fontSize: CGFloat

    public init(_ text: String, fontSize: CGFloat = 12) {
        self.text = text
        self.fontSize = fontSize
    }

    public var body: some View {
        Text(text.uppercased())
            .font(.system(size: fontSize, weight: .semibold))
            .tracking(2.0)
            .foregroundColor(palette.accent)
    }
}

public struct CountTextView: View {
    public let value: Int
    public let fontSize: CGFloat
    public let color: Color

    public init(_ value: Int, fontSize: CGFloat = 56, color: Color) {
        self.value = value
        self.fontSize = fontSize
        self.color = color
    }

    public var body: some View {
        Text(StepFormatters.formatSteps(value))
            .font(StepsyTypography.hero(fontSize))
            .foregroundColor(color)
            .contentTransition(.numericText())
            .animation(.easeOut(duration: 0.25), value: value)
            .accessibilityIdentifier("hero_step_count")
    }
}

public struct StatPillView: View {
    public let systemIcon: String
    public let text: String
    public let tint: Color
    public let glow: Bool

    public init(systemIcon: String, text: String, tint: Color, glow: Bool = false) {
        self.systemIcon = systemIcon
        self.text = text
        self.tint = tint
        self.glow = glow
    }

    public var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemIcon)
                .font(.system(size: 14, weight: .semibold))
            Text(text)
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
        }
        .foregroundColor(tint)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(tint.opacity(glow ? 0.24 : 0.12))
        .clipShape(Capsule())
    }
}

public struct FilterChipLabelView: View {
    @Environment(\.stepsyPalette) private var palette
    public let label: String
    public let isSelected: Bool
    public let action: (() -> Void)?

    public init(_ label: String, isSelected: Bool, action: (() -> Void)? = nil) {
        self.label = label
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        let bg = isSelected ? palette.onSurface : palette.muted
        let ink = isSelected ? palette.background : palette.accent
        Group {
            if let action = action {
                Button(action: action) {
                    chipBody(bg: bg, ink: ink)
                }
                .buttonStyle(.plain)
            } else {
                chipBody(bg: bg, ink: ink)
            }
        }
    }

    private func chipBody(bg: Color, ink: Color) -> some View {
        Text(label)
            .font(.system(size: 14, weight: isSelected ? .bold : .semibold))
            .lineLimit(1)
            .foregroundColor(ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            .background(bg)
            .clipShape(Capsule())
    }
}

public struct PillSelectorView<Value: Hashable>: View {
    @Environment(\.stepsyPalette) private var palette
    public let options: [(value: Value, label: String)]
    public let selected: Value?
    public let compactPadding: Bool
    public let onSelect: (Value) -> Void
    public let onLongClick: (() -> Void)?

    public init(
        options: [(value: Value, label: String)],
        selected: Value?,
        compactPadding: Bool = false,
        onLongClick: (() -> Void)? = nil,
        onSelect: @escaping (Value) -> Void
    ) {
        self.options = options
        self.selected = selected
        self.compactPadding = compactPadding
        self.onLongClick = onLongClick
        self.onSelect = onSelect
    }

    public var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(options.enumerated()), id: \.offset) { _, opt in
                    FilterChipLabelView(opt.label, isSelected: opt.value == selected) {
                        onSelect(opt.value)
                    }
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                            onLongClick?()
                        }
                    )
                    .accessibilityIdentifier("pill_\(opt.label.lowercased().replacingOccurrences(of: " ", with: "_"))")
                    .accessibilityAddTraits(opt.value == selected ? .isSelected : [])
                }
            }
            .padding(.vertical, 4)
            .padding(.horizontal, compactPadding ? 4 : 0)
        }
    }
}

public struct SettingGroupView<Content: View>: View {
    public let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        PanelView {
            VStack(spacing: 0) {
                content
            }
            .padding(.vertical, 4)
        }
    }
}

public struct SettingDividerView: View {
    @Environment(\.stepsyPalette) private var palette

    public var body: some View {
        Divider()
            .background(palette.onSurface.opacity(0.08))
            .padding(.leading, 56)
            .padding(.trailing, 16)
    }
}

public struct SettingRowView<Trailing: View>: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let summary: String?
    public let systemIcon: String
    public let showChevron: Bool
    public let action: (() -> Void)?
    public let trailing: Trailing

    public init(
        title: String,
        summary: String? = nil,
        systemIcon: String,
        showChevron: Bool = true,
        action: (() -> Void)? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.summary = summary
        self.systemIcon = systemIcon
        self.showChevron = showChevron
        self.action = action
        self.trailing = trailing()
    }

    public var body: some View {
        let rowContent = HStack(spacing: 14) {
            Image(systemName: systemIcon)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(palette.accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(palette.onSurface)
                if let summary = summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 13))
                        .foregroundColor(palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            trailing
            if showChevron && action != nil {
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(palette.accent.opacity(0.5))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())

        if let action = action {
            Button(action: action) {
                rowContent
            }
            .buttonStyle(.plain)
        } else {
            rowContent
        }
    }
}

public extension SettingRowView where Trailing == EmptyView {
    init(
        title: String,
        summary: String? = nil,
        systemIcon: String,
        showChevron: Bool = true,
        action: (() -> Void)? = nil
    ) {
        self.init(
            title: title,
            summary: summary,
            systemIcon: systemIcon,
            showChevron: showChevron,
            action: action,
            trailing: { EmptyView() }
        )
    }
}

public struct SwitchSettingView: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let summary: String?
    public let systemIcon: String
    @Binding public var isOn: Bool
    public let isEnabled: Bool
    public let onChange: ((Bool) -> Void)?

    public init(
        title: String,
        summary: String? = nil,
        systemIcon: String,
        isOn: Binding<Bool>,
        isEnabled: Bool = true,
        onChange: ((Bool) -> Void)? = nil
    ) {
        self.title = title
        self.summary = summary
        self.systemIcon = systemIcon
        self._isOn = isOn
        self.isEnabled = isEnabled
        self.onChange = onChange
    }

    public var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemIcon)
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(palette.accent)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(palette.onSurface)
                if let summary = summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 13))
                        .foregroundColor(palette.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Toggle("", isOn: Binding(
                get: { isOn },
                set: { newVal in
                    isOn = newVal
                    onChange?(newVal)
                }
            ))
            .labelsHidden()
            .disabled(!isEnabled)
            .tint(palette.onSurface)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

public struct ToastBannerView: View {
    @Environment(\.stepsyPalette) private var palette
    public let message: String
    public let isSuccess: Bool

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isSuccess ? "checkmark.circle.fill" : "info.circle.fill")
                .foregroundColor(isSuccess ? palette.stepsDay : palette.accent)
            Text(message)
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(palette.onSurface)
                .multilineTextAlignment(.leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.dialogSurface)
        .clipShape(Capsule())
        .shadow(color: .black.opacity(0.18), radius: 10, x: 0, y: 4)
        .padding(.horizontal, 20)
        .accessibilityIdentifier("toast_banner")
    }
}

public struct PrimaryButtonView: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let isEnabled: Bool
    public let action: () -> Void

    public init(_ title: String, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.isEnabled = isEnabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(palette.onPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(palette.primary.opacity(isEnabled ? 1.0 : 0.35))
                .clipShape(Capsule())
        }
        .disabled(!isEnabled)
        .buttonStyle(.plain)
    }
}

public struct SecondaryButtonView: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let action: () -> Void

    public init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(palette.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(palette.muted)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

public struct StepsyDialogShell<Content: View>: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String?
    public let confirmTitle: String?
    public let dismissTitle: String?
    public let confirmEnabled: Bool
    public let onDismiss: () -> Void
    public let onConfirm: (() -> Void)?
    public let content: Content

    public init(
        title: String? = nil,
        confirmTitle: String? = "OK",
        dismissTitle: String? = "Cancel",
        confirmEnabled: Bool = true,
        onDismiss: @escaping () -> Void,
        onConfirm: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.confirmTitle = confirmTitle
        self.dismissTitle = dismissTitle
        self.confirmEnabled = confirmEnabled
        self.onDismiss = onDismiss
        self.onConfirm = onConfirm
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title = title {
                Text(title)
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(palette.onSurface)
            }
            content
            HStack(spacing: 12) {
                if let dismissTitle = dismissTitle {
                    SecondaryButtonView(dismissTitle, action: onDismiss)
                }
                if let confirmTitle = confirmTitle, let onConfirm = onConfirm {
                    PrimaryButtonView(confirmTitle, isEnabled: confirmEnabled, action: onConfirm)
                }
            }
            .padding(.top, 6)
        }
        .padding(22)
        .background(palette.dialogSurface)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .padding(.horizontal, 24)
    }
}

public struct ChoiceOptionDialog: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let description: String?
    public let options: [(value: Int, label: String)]
    public let selected: Int
    public let onSelect: (Int) -> Void
    public let onDismiss: () -> Void

    public init(
        title: String,
        description: String? = nil,
        options: [(value: Int, label: String)],
        selected: Int,
        onSelect: @escaping (Int) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.title = title
        self.description = description
        self.options = options
        self.selected = selected
        self.onSelect = onSelect
        self.onDismiss = onDismiss
    }

    public var body: some View {
        StepsyDialogShell(title: title, confirmTitle: nil, dismissTitle: "Cancel", onDismiss: onDismiss, onConfirm: nil) {
            if let description = description {
                Text(description)
                    .font(.system(size: 13))
                    .foregroundColor(palette.accent)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, opt in
                        Button {
                            onSelect(opt.value)
                        } label: {
                            HStack {
                                Text(opt.label)
                                    .font(.system(size: 16, weight: opt.value == selected ? .semibold : .regular))
                                    .foregroundColor(palette.onSurface)
                                Spacer()
                                if opt.value == selected {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(palette.onSurface)
                                }
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 12)
                            .background(opt.value == selected ? palette.muted : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("choice_option_\(opt.value)")
                        if idx < options.count - 1 {
                            Divider().opacity(0.4)
                        }
                    }
                }
            }
            .frame(maxHeight: 340)
        }
    }
}

public struct StringChoiceDialog: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let options: [(value: String, label: String)]
    public let selected: String
    public let onSelect: (String) -> Void
    public let onDismiss: () -> Void

    public var body: some View {
        StepsyDialogShell(title: title, confirmTitle: nil, dismissTitle: "Cancel", onDismiss: onDismiss, onConfirm: nil) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, opt in
                        Button {
                            onSelect(opt.value)
                        } label: {
                            HStack {
                                Text(opt.label)
                                    .font(.system(size: 16, weight: opt.value == selected ? .semibold : .regular))
                                    .foregroundColor(palette.onSurface)
                                Spacer()
                                if opt.value == selected {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(palette.onSurface)
                                }
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 12)
                            .background(opt.value == selected ? palette.muted : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("string_choice_\(opt.value)")
                        if idx < options.count - 1 {
                            Divider().opacity(0.4)
                        }
                    }
                }
            }
            .frame(maxHeight: 340)
        }
    }
}

public struct NumberInputDialogView: View {
    @Environment(\.stepsyPalette) private var palette
    public let title: String
    public let initialText: String
    public let suffix: String?
    public let allowDecimal: Bool
    public let isValid: (String) -> Bool
    public let onConfirm: (String) -> Void
    public let onDismiss: () -> Void
    @State private var text: String

    public init(
        title: String,
        initialText: String,
        suffix: String? = nil,
        allowDecimal: Bool = false,
        isValid: @escaping (String) -> Bool = { !$0.isEmpty },
        onConfirm: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.title = title
        self.initialText = initialText
        self.suffix = suffix
        self.allowDecimal = allowDecimal
        self.isValid = isValid
        self.onConfirm = onConfirm
        self.onDismiss = onDismiss
        self._text = State(initialValue: initialText)
    }

    public var body: some View {
        StepsyDialogShell(
            title: title,
            confirmTitle: "OK",
            dismissTitle: "Cancel",
            confirmEnabled: isValid(text),
            onDismiss: onDismiss,
            onConfirm: { onConfirm(text) }
        ) {
            HStack {
                TextField("", text: $text)
                    .keyboardType(allowDecimal ? .decimalPad : .numberPad)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(palette.onSurface)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(palette.muted)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityIdentifier("number_input_field")
                if let suffix = suffix {
                    Text(suffix)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(palette.accent)
                }
            }
        }
    }
}

public extension View {
    @ViewBuilder
    func stepsyPresentationBackground(_ color: Color) -> some View {
        if #available(iOS 16.4, *) {
            self.presentationBackground(color)
        } else {
            self
        }
    }
}
