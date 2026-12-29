// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/WidgetConfigViewModel.swift - Widget configuration editor state for all 4 Stepsy widget species.

import Foundation
import Combine

@MainActor
public final class WidgetConfigViewModel: ObservableObject {
    private let env: AppEnvironment
    public let widgetType: WidgetConfigType
    private let store: WidgetPrefsStore

    @Published public var values: WidgetConfigValues
    @Published public var previewSteps: Int = 6240

    public init(env: AppEnvironment, widgetType: WidgetConfigType, widgetId: Int = 0) {
        self.env = env
        self.widgetType = widgetType
        self.store = WidgetPrefsStore(widgetId: widgetId)
        let loaded = store.load(defaultStepCountFormat: widgetType.defaultStepCountFormat)
        self.values = loaded
        self.previewSteps = env.preferences.steps
    }

    public func save() {
        store.save(values)
    }

    public func shufflePreview() {
        let candidates = [1240, 4320, 6240, 8500, 10000, 12480, 15320]
        previewSteps = candidates.randomElement() ?? 6240
    }

    public var previewPayload: WidgetRenderPayload {
        WidgetRenderCalculator.computePayload(
            type: widgetType,
            steps: previewSteps,
            goal: env.preferences.dailyGoalTarget,
            values: values,
            stepLengthCm: env.preferences.stepLength,
            unitSystem: env.preferences.unitSystem
        )
    }

    public func resetToDefaults() {
        values = WidgetConfigValues(stepCountFormat: widgetType.defaultStepCountFormat)
    }
}
