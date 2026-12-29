<!-- SPDX-License-Identifier: GPL-3.0-only -->
# Stepsy for iOS

Native Swift + SwiftUI iOS port of [Stepsy](https://github.com/nvllz/stepsy) (upstream commit `2107beb`), licensed under **GNU GPL v3.0 only (`GPL-3.0-only`)**.

Stepsy is a privacy-first, offline step counter that uses low-power motion sensing to track daily steps, hourly distributions, goals, streaks, personal records, milestone badges, detailed period reports, and local JSON/CSV backups.

## Features

- **CoreMotion Step Tracking**: Uses `CMPedometer` (`CoreMotionPedometerProvider`) with an injectable `PedometerProvider` protocol and deterministic `SimulatedPedometerProvider` for Simulator and UI tests.
- **Daily Steps Dashboard**: Hero step counter, 10-lap gradient progress bar, distance/calorie/daily-average stat pills, streak badge, filter pills (Today, Week, Month, 7 days, 30 days, All time, years), and interactive swipe navigation across days and months.
- **Charts**: Hourly (bar/line toggle with day-start shifting), Daily/Weekly bar charts, Monthly averages, and weekday averages.
- **Interactive Month Calendar**: Heatmap, goal wash gradients, multi-lap indicator, goal streak underline, and month overview navigation.
- **Manual Step Adjustments**: Edit today or any historical day's step count with decrease confirmation, hourly adjustment tracking, and SQLite persistence.
- **Pause & Timed Pause**: Indefinite pause or timed pause presets (30 min, 1 hour, 2 hours, custom resume time) with automatic resume on expiry.
- **Detailed Reports**: Week, Month, Year, and Custom range (up to 366 days) with comparison insights, goal runs, heatmap, milestones achieved, and time-of-day rhythm donut chart.
- **Achievements & Milestones**: All-time totals, top 3 days, best week/month, longest goal streak, 20 milestone tiers with emoji badges, next milestone progress, detail modal, and JSON cache.
- **Daily Goals & Encouraging Notifications**: Goal presets (Off, 5k, 7k, 10k) or custom target, daily goal alert toggle, encouraging reminder threshold sliders (1 or 2 reminders/day), and live step notification preferences.
- **Backup, Restore & Auto-Backup**: Full `.json` backup, legacy `.csv` export, automatic retention-pruned local backups, and import support for Stepsy full JSON, legacy CSV, Path JSON, and Paseo SQLite databases.
- **Widgets Preview & Configurator**: Interactive preview and customization for Ring, Compact, Plain, and Icon widget styles (format, theme mode, scale, opacity, visibility toggles).
- **Settings & Debug Tools**: Height/step length/weight (metric & imperial), unit system, day-start hour with delayed rollover safety, date formats, first day of week, theme (System/Light/Dark), hourly breakdown toggle, hint restoration, and deterministic seeded mock data generator.

## Architecture

- `Sources/StepsyCore` (`StepsyCore` static library): Models, formatters, SQLite persistence, motion/slot engine, report computations, achievements, backups, notifications, widgets, and ViewModels. Zero external dependencies.
- `Sources/StepsyApp` (`Stepsy` SwiftUI app): Theme, shared components, custom Canvas charts, calendar, and all screens.
- `Tests/StepsyTests` (`StepsyTests` unit/integration bundle): Links only `StepsyCore` for fast simulator execution.
- `UITests/StepsyUITests` (`StepsyUITests` XCUITest bundle): Exercises real end-to-end UI journeys on iOS Simulator.

## Building & Testing

Requires macOS with Xcode 16+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
xcodegen generate
xcodebuild test -project Stepsy.xcodeproj -scheme Stepsy \
  -destination "platform=iOS Simulator,name=iPhone 16"
```

## Upstream Attribution

- Upstream Android project: [nvllz/stepsy](https://github.com/nvllz/stepsy) @ `2107beb`
- Original inspiration: [MotionMate](https://github.com/0xf4b1/motionmate) by `0xf4b1`
- License: `GPL-3.0-only` (see [LICENSE](LICENSE) and [NOTICE](NOTICE))
