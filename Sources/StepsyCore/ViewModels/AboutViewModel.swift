// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/AboutViewModel.swift - About screen metadata, links, and credits model.

import Foundation

public struct AboutLinkItem: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let summary: String
    public let url: URL

    public init(id: String, title: String, summary: String, url: URL) {
        self.id = id
        self.title = title
        self.summary = summary
        self.url = url
    }
}

public enum AboutInfo {
    public static let appName = "Stepsy"
    public static let version = "1.0.0"
    public static let repoURL = URL(string: "https://github.com/nvllz/stepsy")!
    public static let releasesURL = URL(string: "https://github.com/nvllz/stepsy/releases")!
    public static let issuesURL = URL(string: "https://github.com/nvllz/stepsy/issues")!
    public static let authorURL = URL(string: "https://github.com/nvllz")!
    public static let originalURL = URL(string: "https://github.com/0xf4b1/motionmate")!
    public static let licenseURL = URL(string: "https://www.gnu.org/licenses/gpl-3.0.html")!
    public static let iosPortURL = URL(string: "https://github.com/MaurerAnton/stepsy-ios")!

    public static let links: [AboutLinkItem] = [
        AboutLinkItem(
            id: "source",
            title: "Source code",
            summary: "github.com/nvllz/stepsy",
            url: repoURL
        ),
        AboutLinkItem(
            id: "bug",
            title: "Report a bug",
            summary: "github.com/nvllz/stepsy/issues",
            url: issuesURL
        ),
        AboutLinkItem(
            id: "author",
            title: "Author",
            summary: "nvllz",
            url: authorURL
        ),
        AboutLinkItem(
            id: "original",
            title: "Original idea",
            summary: "MotionMate by 0xf4b1",
            url: originalURL
        ),
        AboutLinkItem(
            id: "ios-port",
            title: "iOS native port",
            summary: "github.com/MaurerAnton/stepsy-ios",
            url: iosPortURL
        ),
        AboutLinkItem(
            id: "license",
            title: "License",
            summary: "GNU GPL v3.0",
            url: licenseURL
        ),
    ]

    public static var versionSummary: String {
        "Version \(version)"
    }
}
