<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Stepsy iOS Parity Matrix

Upstream: `nvllz/stepsy` @ `2107beb` (20,592 Kotlin LOC, `GPL-3.0-only`)
Target: Native iOS Swift + SwiftUI (`StepsyCore` + `Stepsy`), zero external dependencies, `GPL-3.0-only`.

## 1. Core Utility & Data Files

| Upstream Kotlin File | iOS Swift Counterpart | Parity Notes |
|---|---|---|
| `util/AppPreferences.kt` | `Sources/StepsyCore/Util/AppPreferences.swift` | All 36 preference keys, defaults, export exclusions, day-start rule persistence, and backup settings snapshot/restore. |
| `util/Database.kt` | `Sources/StepsyCore/Util/Database.swift` | SQLite3 `History`, `Slots`, `Adjust` tables, v1 timestamp migration, dirty-mask slot persistence, change stamp, day parts SQL. |
| `util/Util.kt` | `Sources/StepsyCore/Util/StepFormatters.swift` | Unit conversions, day-start shifting/labels, milestone list and badges, short/kcal formatting, date/time helpers, body metrics display. |
| `util/StreakCalculator.kt` | `Sources/StepsyCore/Util/StreakCalculator.swift` | Consecutive daily goal streak ending today/yesterday and formatted streak line. |
| `util/BackupExport.kt` | `Sources/StepsyCore/Backup/BackupExport.swift` | Full JSON (format, version, app, history, hourly slots/adjustments, non-excluded settings) and CRLF legacy CSV export. |
| `util/BackupImport.kt` | `Sources/StepsyCore/Backup/BackupImport.swift` | Format detection (FULL, CSV, PATH, PASEO, INVALID, UNSUPPORTED) and resilient full import validation with timestamp date snapping. |
| `util/BackupScheduler.kt` | `Sources/StepsyCore/Backup/BackupScheduler.swift` | Next backup delay calculation, backup creation, retention pruning per extension pool, backup/cleanup task modes. |
| `util/ReportCompute.kt` | `Sources/StepsyCore/Reports/ReportCompute.swift` | Exact period buckets, total/avg/bestDay/goalDays/longestGoalRun, bars, period deltas, goal runs, complete weeks/months/years, all 10 insight types, day parts. |
| `util/ReportData.kt` | `Sources/StepsyCore/Reports/ReportData.swift` | Change-stamp snapshot cache, extended day series, heatmap LRU cache, milestones loader, day parts table. |
| `util/ReportModels.kt` | `Sources/StepsyCore/Models/ReportModels.swift` | `ReportKind`, `ReportBucket`, `ReportPeriod`, `DaySeries` prefix sums, `ReportBar`, `PeriodDelta`, `Insight`, `PeriodReport`, `DayPartStats`, `ReportBounds`. |
| `util/AchievementsCacheUtil.kt` | `Sources/StepsyCore/Achievements/AchievementsCacheUtil.swift` | Schema v4 JSON cache with validation, seen milestones persistence, corrupt payload discard. |
| `util/GoalNotificationWorker.kt` | `Sources/StepsyCore/Notifications/GoalNotificationEngine.swift` | Daily goal alert, encouraging reminder cap (2/day), threshold state persistence (`day|count|thresholds`), milestone alerts, notification channels. |
| `util/NotificationChannels.kt` | `Sources/StepsyCore/Notifications/GoalNotificationEngine.swift` | Channel identifiers and metadata mapped to local notification items. |
| `util/TimedPauseManager.kt` | `Sources/StepsyCore/Notifications/TimedPauseManager.swift` | Pause end time storage, active/expiry checks, remaining-time string, wall-clock resume timestamp calculation. |
| `util/TrackingAccess.kt` | `Sources/StepsyCore/Pedometer/PedometerProvider.swift` | Pedometer availability, authorization state, and query/start/stop protocol with `CoreMotionPedometerProvider`. |
| `util/MockData.kt` | `Sources/StepsyCore/Achievements/MilestoneSeedGenerator.swift` | Seeded SplitMix64 generator for 6m/1y/3y walk history, hourly distributions, effort tiers, focus profiles, and adjustments. |
| `util/WidgetManager.kt` | `Sources/StepsyCore/Widgets/WidgetPrefs.swift` | `WidgetUpdateCoordinator` deduplication plus render payload calculator for all 4 widget species. |

## 2. Motion Service & Receivers

| Upstream Kotlin File | iOS Swift Counterpart | Parity Notes |
|---|---|---|
| `service/MotionService.kt` | `Sources/StepsyCore/Pedometer/MotionEngine.swift` | Cumulative counter delta baseline with reset handling, vehicle filter hook, hourly 24-slot accumulation with window cache, milestone crossing, daily goal & encouraging triggers, import hold, manual step edit + adjustments, pause/resume/timed pause, day rollover persistence. |
| `service/MidnightResetReceiver.kt` | `MotionEngine.todayDateString()` / `StepFormatters.nextLabelChangeMs` | Logical day change detection and rollover handling. |
| `service/TimedPauseReceiver.kt` | `MotionEngine.checkTimedPauseExpiry()` / `TimedPauseManager` | Timed pause expiry auto-resume. |
| `service/OnBootReceiver.kt` / `AppUpdateReceiver.kt` | `AppEnvironment.startMotionTracking()` / `MotionEngine.bootstrap()` | Startup bootstrap and preference refresh. |
| `ui/Widget*Provider.kt` | `Sources/StepsyCore/Models/WidgetModels.swift` + `WidgetGalleryScreen.swift` | All 4 widget species (Icon, Compact, Plain, Ring) with formats, palettes, ring progress steps, and interactive preview. |
| `api/StepsyControlReceiver.kt` / `StepsyTileService.kt` / `TileDialogActivity.kt` | `HomeScreen` Pause FAB + `pauseStepCountingSheet` | Pause/resume and timed pause options (30m, 1h, 2h, custom time, indefinitely). |

## 3. Screens & UI Flows

| Upstream Compose Screen | iOS SwiftUI Counterpart | Parity Notes |
|---|---|---|
| `ui/MainActivity.kt` | `Sources/StepsyApp/StepsyRootView.swift` + `StepsyApp.swift` | Onboarding gate, theme switching, motion tracking startup. |
| `ui/HomeScreen.kt` + `HomeData.kt` | `Sources/StepsyApp/Screens/HomeScreen.swift` + `Sources/StepsyCore/Home/HomeBuilder.swift` + `ViewModels/HomeViewModel.swift` | Filter pills, swipe day/month navigation, hero count, 10-lap progress bar, stat pills, streak badge, hourly/daily/monthly charts, month calendar, edit dialogs, filter picker, pause FAB. |
| `ui/ReportsScreen.kt` | `Sources/StepsyApp/Screens/ReportsScreen.swift` + `ViewModels/ReportsViewModel.swift` | Week/Month/Year/Custom reports, floating period controls, custom range calendar picker with 7/30/90 presets and 366-day limit, insights, charts, time-of-day donut, milestones. |
| `ui/DailyGoalsScreen.kt` | `Sources/StepsyApp/Screens/DailyGoalsScreen.swift` + `ViewModels/DailyGoalsViewModel.swift` | Goal hero, presets + custom dialog, goal alerts, 1/2 reminder sliders and summary, sample reminder, step notification mode, sound/alerts sheet. |
| `ui/SettingsScreen.kt` + `SetupGapsCard.kt` | `Sources/StepsyApp/Screens/SettingsScreen.swift` + `ViewModels/SettingsViewModel.swift` | Height (metric & ft/in), step length, weight, vehicle filter, hourly toggle + clear confirmation, unit system, day start hour with delayed-switch toast, date format, first day of week, theme, backup, restore hints, mock data, clear data. |
| `ui/BackupScreen.kt` | `Sources/StepsyApp/Screens/BackupScreen.swift` + `ViewModels/BackupViewModel.swift` | File import/export via SwiftUI `fileImporter`/`fileExporter`, full JSON, CSV, auto-backup frequency/retention/location configuration. |
| `ui/AchievementsScreen.kt` + `AchievementsData.kt` | `Sources/StepsyApp/Screens/AchievementsScreen.swift` + `AchievementsEngine.swift` + `ViewModels/AchievementsViewModel.swift` | All-time hero, top 3 days with proportional bars, records rows, milestone shelf with new-badge halo, next milestone dashed tile, bell notifications toggle, milestone detail sheet. |
| `ui/AboutScreen.kt` | `Sources/StepsyApp/Screens/AboutScreen.swift` + `ViewModels/AboutViewModel.swift` | Version pill, source/bug/author/original/iOS-port/license links. |
| `ui/onboarding/OnboardingFlow.kt` + `OnboardingPages.kt` | `Sources/StepsyApp/Screens/OnboardingScreen.swift` + `ViewModels/OnboardingViewModel.swift` | Welcome/data import, step sensor authorization, battery background info, height/weight estimates, daily goal selection. |
| `ui/components/HeroBar.kt` | `StepsyCharts.swift` (`HeroProgressBarView`) | Canvas 10-lap strata gradient, sheen hairline, glowing knobs. |
| `ui/components/StepsBarChart.kt` / `DayLineChart.kt` | `StepsyCharts.swift` (`StepsBarChartView`, `HourlyDayBarChartView`, `HourlyDayLineChartView`) | Bar charts with goal/avg lines and hourly cumulative line chart with goal dash. |
| `ui/components/MonthCalendar.kt` | `StepsyCharts.swift` (`MonthCalendarView`) + `ReportPresenters.swift` (`MonthCalendarBuilder`) | Month pager, heatmap opacity, goal wash gradient for multi-lap days, streak indicator. |
| `ui/components/DayPartsPanel.kt` | `StepsyCharts.swift` (`DayPartsPanelView`) | Canvas donut chart, partner legend, rush rhythm headline and coverage detail. |
| `ui/components/*` | `Sources/StepsyApp/Components/StepsyComponents.swift` | Screen header, panels, section labels, pills, stat pills, setting rows/switches, dialogs, toasts, flow layout. |

## 4. Test Mapping

| Test Suite | Coverage |
|---|---|
| `StepFormattersTests` | Weekday conversions, `YearMonth` arithmetic, step/kcal/short formatting, distance/calorie math, all 20 milestone badges, day-start shift/label/switch/next-change, ISO date validation, timestamp snapping, body metric conversions. |
| `DatabaseTests` | History CRUD, aggregates, change-stamp rules, exclusive range queries, dirty-mask slot writes, day-part SQL grouping, adjustments, range queries, clear operations, backup replace, SQLite v1-to-v2 timestamp migration. |
| `MotionEngineTests` | Counter baseline/reset deltas, vehicle filter, pause/resume, timed pause auto-resume, hourly slots, manual edits + hourly adjustments, historical day edits, day rollover, milestone deduplication, daily goal & encouraging alerts, import hold. |
| `ReportComputeTests` | Period navigation, `DaySeries` prefix sums/extension, bucket selection, full report build, goal runs & records, deltas, milestone dates, day parts 80% inclusion rule, active weekday insight, `ReportDataStore` cache/invalidation. |
| `HomeBuilderTests` | Selection/filter persistence, today/picked/range summaries, weekday averages, monthly past-12/all-time charts, hourly rotation/day/average, streak dates and goal multiplier. |
| `BackupTests` | Full JSON round-trip, unsupported/invalid detection, CSV export + timestamp snapping import, Path JSON import with settings, Paseo SQLite database import, scheduler retention pruning and delay calculation. |
| `AchievementsAndNotificationsTests` | Records/top3/streak/milestones computation, achievements cache round-trip, deterministic mock data generator, encouraging notification daily cap, timed pause manager, announcements/hints/widgets config & payload calculation. |
| `ViewModelIntegrationTests` | End-to-end `HomeViewModel`, `ReportsViewModel`, `SettingsViewModel`, `DailyGoalsViewModel`, `BackupViewModel`, `AchievementsViewModel`, `StreakCalculator`, and `OnboardingViewModel` transitions. |
| `StepsyUITests` | Real XCUITest journeys: seeded dashboard display, step count edit, pause/resume & timed pause sheet, chart toggles & calendar, Reports period switching, Daily Goals presets/custom dialog, Settings/Backup/About navigation, Achievements & Widget gallery. |
