// SPDX-License-Identifier: GPL-3.0-only
// Screens/AboutScreen.swift - App version, upstream attribution, license, and source links.

import SwiftUI
import StepsyCore

public struct AboutScreen: View {
    @Environment(\.stepsyPalette) private var palette
    @Environment(\.openURL) private var openURL
    public let onBack: () -> Void

    public init(onBack: @escaping () -> Void) {
        self.onBack = onBack
    }

    public var body: some View {
        VStack(spacing: 0) {
            ScreenHeaderView(title: "About", onBack: onBack)

            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 26, style: .continuous)
                            .fill(palette.onSurface.opacity(0.06))
                            .frame(width: 92, height: 92)
                            .overlay {
                                Image(systemName: "figure.walk.circle.fill")
                                    .font(.system(size: 52))
                                    .foregroundColor(palette.onSurface)
                            }
                        Text("Stepsy")
                            .font(.system(size: 28, weight: .bold))
                            .foregroundColor(palette.onSurface)
                        Button {
                            openURL(AboutInfo.releasesURL)
                        } label: {
                            Text(AboutInfo.versionSummary)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(palette.accent)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(palette.muted)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 8)

                    SettingGroupView {
                        ForEach(Array(AboutInfo.links.enumerated()), id: \.offset) { idx, item in
                            if idx > 0 { SettingDividerView() }
                            SettingRowView(
                                title: item.title,
                                summary: item.summary,
                                systemIcon: iconFor(item.id),
                                action: {
                                    openURL(item.url)
                                }
                            )
                            .accessibilityIdentifier("about_link_\(item.id)")
                        }
                    }

                    Text("Stepsy iOS is an open-source native port licensed under GNU GPL v3.0. All step data stays locally on your device.")
                        .font(.system(size: 12))
                        .foregroundColor(palette.accent)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)

                    Spacer().frame(height: 32)
                }
                .padding(.horizontal, 16)
            }
        }
        .background(palette.background.ignoresSafeArea())
    }

    private func iconFor(_ id: String) -> String {
        switch id {
        case "source": return "chevron.left.forwardslash.chevron.right"
        case "bug": return "ladybug"
        case "author": return "person"
        case "original": return "lightbulb"
        case "ios-port": return "iphone"
        default: return "doc.text"
        }
    }
}
