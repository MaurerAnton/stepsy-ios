// SPDX-License-Identifier: GPL-3.0-only
// StepsyRootView.swift - Root navigation router, onboarding gate, and theme wiring.

import SwiftUI
import StepsyCore

public struct StepsyRootView: View {
    @ObservedObject public var envRef: AppEnvironmentReference
    @Environment(\.colorScheme) private var systemScheme

    @StateObject private var homeVM: HomeViewModel
    @StateObject private var onboardingVM: OnboardingViewModel
    @State private var path: [AppRoute] = []
    @State private var showOnboarding: Bool

    public init(env: AppEnvironment) {
        let ref = AppEnvironmentReference(env: env)
        self._envRef = ObservedObject(wrappedValue: ref)
        self._homeVM = StateObject(wrappedValue: HomeViewModel(env: env))
        self._onboardingVM = StateObject(wrappedValue: OnboardingViewModel(env: env))
        self._showOnboarding = State(initialValue: !env.preferences.onboardingCompleted)
    }

    private var effectivePalette: StepsyPalette {
        let theme = envRef.env.preferences.theme
        switch theme {
        case "light":
            return .light
        case "dark":
            return .dark
        default:
            return systemScheme == .dark ? .dark : .light
        }
    }

    public var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                if showOnboarding {
                    OnboardingScreen(vm: onboardingVM) {
                        showOnboarding = false
                        homeVM.refreshAll()
                    }
                } else {
                    HomeScreen { route in
                        path.append(route)
                    }
                }
            }
            .navigationDestination(for: AppRoute.self) { route in
                destination(for: route)
                    .environment(\.stepsyPalette, effectivePalette)
                    .toolbar(.hidden, for: .navigationBar)
            }
        }
        .preferredColorScheme(preferredColorScheme)
        .environment(\.stepsyPalette, effectivePalette)
        .environmentObject(envRef)
        .environmentObject(homeVM)
        .onAppear {
            AppEnvironmentHolder.shared = envRef.env
            envRef.env.startMotionTracking()
            if !showOnboarding {
                homeVM.refreshAll()
            }
        }
    }

    private var preferredColorScheme: ColorScheme? {
        switch envRef.env.preferences.theme {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .reports:
            ReportsScreen(vm: ReportsViewModel(env: envRef.env)) {
                if !path.isEmpty { path.removeLast() }
            }
        case .dailyGoals:
            DailyGoalsScreen(vm: DailyGoalsViewModel(env: envRef.env)) {
                if !path.isEmpty { path.removeLast() }
            }
        case .settings:
            SettingsScreen(vm: SettingsViewModel(env: envRef.env)) {
                if !path.isEmpty { path.removeLast() }
            } onOpenBackup: {
                path.append(.backup)
            }
        case .backup:
            BackupScreen(vm: BackupViewModel(env: envRef.env)) {
                if !path.isEmpty { path.removeLast() }
            }
        case .achievements(let milestone):
            AchievementsScreen(vm: AchievementsViewModel(env: envRef.env), initialMilestone: milestone) {
                if !path.isEmpty { path.removeLast() }
            }
        case .about:
            AboutScreen {
                if !path.isEmpty { path.removeLast() }
            }
        case .widgets:
            WidgetGalleryScreen {
                if !path.isEmpty { path.removeLast() }
            }
        }
    }
}
