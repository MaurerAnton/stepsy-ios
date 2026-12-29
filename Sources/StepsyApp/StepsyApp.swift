// SPDX-License-Identifier: GPL-3.0-only
// StepsyApp.swift - Native iOS application entry point for Stepsy.

import SwiftUI
import StepsyCore

@main
public struct StepsyApp: App {
    @StateObject private var envRef: AppEnvironmentReference

    public init() {
        let env = AppEnvironment.makeLive()
        AppEnvironmentHolder.shared = env
        self._envRef = StateObject(wrappedValue: AppEnvironmentReference(env: env))
    }

    public var body: some Scene {
        WindowGroup {
            RootHostView(envRef: envRef)
        }
    }
}

private struct RootHostView: View {
    @ObservedObject var envRef: AppEnvironmentReference

    var body: some View {
        StepsyRootView(env: envRef.env)
    }
}
