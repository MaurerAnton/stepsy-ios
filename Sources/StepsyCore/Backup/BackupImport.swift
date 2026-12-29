// SPDX-License-Identifier: GPL-3.0-only
// Backup/BackupImport.swift - Format detection and full/CSV/Path/Paseo import engine.

import Foundation
import SQLite3

private let SQLITE_TRANSIENT_IMPORT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public final class BackupImport {
    private static let fileProbeChars = 65536
    private static let settingsKeyMaxLength = 64
    private static let sqliteHeader = "SQLite format 3\u{0000}"
    private static let pathThemes: Set<String> = ["system", "light", "dark"]

    private struct ParsedBackup {
        var entries: [(String, Int)] = []
        var slots: [(String, Int, Int)] = []
        var adjustments: [(String, Int, Int)] = []
        var settings: [ExportedSetting] = []
        var failed: Int = 0
    }

    private let database: StepDatabaseProtocol
    private let preferences: AppPreferences

    public init(database: StepDatabaseProtocol, preferences: AppPreferences) {
        self.database = database
        self.preferences = preferences
    }

    public func hasHistory() -> Bool {
        database.firstEntry != nil
    }

    public func detectFormat(data: Data) -> BackupFormat {
        guard !data.isEmpty else { return .invalid }
        guard let text = String(data: data, encoding: .utf8) else {
            return isPaseoDatabase(data: data) ? .paseo : .invalid
        }
        let trimmed = text.drop(while: { $0.isWhitespace })
        guard let first = trimmed.first else { return .invalid }
        if first == "{" {
            return readJsonHeaderFormat(text)
        }
        if isPaseoDatabase(data: data) {
            return .paseo
        }
        if isCsvValid(text) {
            return .csv
        }
        return .invalid
    }

    public func isCsvValid(_ text: String) -> Bool {
        var checked = 0
        var offset = text.startIndex
        while offset < text.endIndex && checked < Self.fileProbeChars {
            let next = text.index(after: offset)
            let line = String(text[offset..<next])
            offset = next
            checked += 1
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
            let split = splitCsvLine(line)
            guard split.count >= 2 else { continue }
            let stepsStr = split[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard Int(stepsStr) != nil else { continue }
            if parseImportDate(split[0].trimmingCharacters(in: .whitespacesAndNewlines)) != nil {
                return true
            }
        }
        return false
    }

    private func splitCsvLine(_ line: String) -> [String] {
        line.trimmingCharacters(in: .newlines).components(separatedBy: ",")
    }

    private func isPaseoDatabase(data: Data) -> Bool {
        let headerBytes = Array(Self.sqliteHeader.utf8)
        guard data.count >= headerBytes.count else { return false }
        for i in 0..<headerBytes.count where data[i] != headerBytes[i] {
            return false
        }
        return true
    }

    private func readJsonHeaderFormat(_ text: String) -> BackupFormat {
        guard let obj = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
            return .invalid
        }
        let formatStr = obj["format"] as? String
        let formatValid = formatStr == BackupExport.formatId
        let version: Int
        if let v = obj["version"] as? Int {
            version = v
        } else if let v = obj["version"] as? NSNumber {
            version = v.intValue
        } else {
            version = -1
        }
        let isPathExport = obj["step_history_list"] != nil
        if formatValid && version > BackupExport.formatVersion {
            return .unsupported
        }
        if formatValid && version >= 1 {
            return .full
        }
        if !formatValid && isPathExport {
            return .path
        }
        return .invalid
    }

    public func importAndReplace(data: Data) -> BackupImportOutcome {
        let format = detectFormat(data: data)
        switch format {
        case .csv:
            return importCsv(data: data)
        case .path:
            return importPath(data: data)
        case .paseo:
            return importPaseo(data: data)
        case .full:
            return importFull(data: data)
        case .unsupported:
            return .unsupported
        case .invalid:
            return .failed
        }
    }

    private func importCsv(data: Data) -> BackupImportOutcome {
        guard let text = String(data: data, encoding: .utf8) else { return .failed }
        var entries: [(String, Int)] = []
        var failed = 0
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            let split = splitCsvLine(line)
            if split.count < 2 {
                failed += 1
                continue
            }
            guard let steps = Int(split[1].trimmingCharacters(in: .whitespacesAndNewlines)),
                  let dateStr = parseImportDate(split[0].trimmingCharacters(in: .whitespacesAndNewlines)) else {
                failed += 1
                continue
            }
            entries.append((dateStr, steps))
        }
        database.clearAllAndImport(entries: entries)
        return finishImport(rows: entries.count, failed: failed) { date in
            entries.filter { $0.0 == date }.reduce(0) { $0 + $1.1 }
        }
    }

    private func importPath(data: Data) -> BackupImportOutcome {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failed
        }
        var entries: [String: Int] = [:]
        var failed = 0
        var dailyGoal = 0
        var theme: String?

        if let list = obj["step_history_list"] as? [Any] {
            for item in list {
                if item is NSNull {
                    failed += 1
                    continue
                }
                guard let raw = item as? String else {
                    failed += 1
                    continue
                }
                if let colon = raw.firstIndex(of: ":") {
                    let date = raw[..<colon].trimmingCharacters(in: .whitespacesAndNewlines)
                    let stepsStr = raw[raw.index(after: colon)...].trimmingCharacters(in: .whitespacesAndNewlines)
                    if let steps = Int(stepsStr), steps >= 0, StepFormatters.isValidISODate(date) {
                        entries[date] = steps
                    } else {
                        failed += 1
                    }
                } else {
                    failed += 1
                }
            }
        }
        if let g = obj["daily_goal"] as? NSNumber {
            dailyGoal = g.intValue
        } else if let gStr = obj["daily_goal"] as? String, let g = Int(gStr) {
            dailyGoal = g
        }
        if let t = obj["theme_mode"] as? String {
            theme = t.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let sortedEntries = entries.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        database.clearAllAndImport(entries: sortedEntries)
        if dailyGoal > 0 {
            preferences.dailyGoalTarget = dailyGoal
        }
        if let t = theme, Self.pathThemes.contains(t) {
            preferences.theme = t
        }
        return finishImport(rows: sortedEntries.count, failed: failed) { date in
            entries[date] ?? 0
        }
    }

    private func importPaseo(data: Data) -> BackupImportOutcome {
        let tmpURL = FileManager.default.temporaryDirectory.appendingPathComponent("paseo_import_\(UUID().uuidString).db")
        defer { try? FileManager.default.removeItem(at: tmpURL) }
        do {
            try data.write(to: tmpURL)
        } catch {
            return .failed
        }
        var handle: OpaquePointer?
        guard sqlite3_open_v2(tmpURL.path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db = handle else {
            if let h = handle { sqlite3_close(h) }
            return .failed
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        let query = "SELECT * FROM hours"
        guard sqlite3_prepare_v2(db, query, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
            return .failed
        }
        defer { sqlite3_finalize(s) }

        let colCount = sqlite3_column_count(s)
        func colIndex(_ name: String) -> Int32 {
            for i in 0..<colCount {
                if let cName = sqlite3_column_name(s, i), String(cString: cName) == name {
                    return i
                }
            }
            return -1
        }

        let dateIdx = colIndex("date")
        let hourIdx = colIndex("time") >= 0 ? colIndex("time") : colIndex("hour")
        let startIdx = colIndex("startSteps")
        let endIdx = colIndex("endSteps")
        let editIdx = colIndex("edit")
        guard dateIdx >= 0, startIdx >= 0, endIdx >= 0 else { return .failed }

        var hourlyByDate: [String: [Int]] = [:]
        var hourlyOrder: [String] = []
        var dailyExtra: [String: Int] = [:]
        var failed = 0

        while sqlite3_step(s) == SQLITE_ROW {
            let dateRaw = sqlite3_column_text(s, dateIdx).map { String(cString: $0) }
            guard let date = parsePaseoDate(dateRaw) else {
                failed += 1
                continue
            }
            let isEdit = editIdx >= 0 && sqlite3_column_int64(s, editIdx) == 1
            let startNull = sqlite3_column_type(s, startIdx) == SQLITE_NULL
            let endNull = sqlite3_column_type(s, endIdx) == SQLITE_NULL
            var steps: Int?
            if isEdit {
                steps = endNull ? nil : Int(sqlite3_column_int64(s, endIdx))
            } else if startNull || endNull {
                steps = nil
            } else {
                steps = Int(sqlite3_column_int64(s, endIdx) - sqlite3_column_int64(s, startIdx))
            }
            guard let clampedSteps = steps.map({ max(0, $0) }) else {
                failed += 1
                continue
            }
            let hour: Int?
            if hourIdx >= 0 && sqlite3_column_type(s, hourIdx) != SQLITE_NULL {
                let h = Int(sqlite3_column_int64(s, hourIdx))
                hour = (h >= 0 && h < StepsDatabase.slotCount) ? h : nil
            } else {
                hour = nil
            }
            if let h = hour {
                if hourlyByDate[date] == nil {
                    hourlyByDate[date] = [Int](repeating: 0, count: StepsDatabase.slotCount)
                    hourlyOrder.append(date)
                }
                hourlyByDate[date]?[h] += clampedSteps
            } else {
                dailyExtra[date] = (dailyExtra[date] ?? 0) + clampedSteps
            }
        }

        var entriesMap: [String: Int] = [:]
        var slotsMap: [String: [Int]] = [:]
        for (date, hourly) in hourlyByDate {
            let hasHourly = hourly.contains { $0 > 0 }
            let extra = dailyExtra[date] ?? 0
            let total = hourly.reduce(0, +) + extra
            if total > 0 {
                entriesMap[date] = total
                if hasHourly {
                    slotsMap[date] = hourly
                }
            }
        }
        for (date, extra) in dailyExtra where hourlyByDate[date] == nil && extra > 0 {
            entriesMap[date] = extra
        }
        let sortedEntries = entriesMap.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        database.clearAllAndInsert(entries: sortedEntries, slots: slotsMap, adjustments: [])
        return finishImport(rows: sortedEntries.count, failed: failed) { date in
            entriesMap[date] ?? 0
        }
    }

    private func parsePaseoDate(_ raw: String?) -> String? {
        guard let raw = raw, raw.count == 8, raw.allSatisfy({ $0.isNumber }) else { return nil }
        let full = "\(raw.prefix(4))-\(raw.dropFirst(4).prefix(2))-\(raw.dropFirst(6))"
        return StepFormatters.isValidISODate(full) ? full : nil
    }

    private func importFull(data: Data) -> BackupImportOutcome {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return .failed
        }
        guard let format = obj["format"] as? String, format == BackupExport.formatId else {
            return .failed
        }
        let version = (obj["version"] as? NSNumber)?.intValue ?? -1
        if version > BackupExport.formatVersion { return .unsupported }
        if version < 1 { return .failed }

        var parsed = ParsedBackup()

        if let history = obj["history"] as? [[Any]] {
            for row in history {
                guard row.count >= 2,
                      let date = row[0] as? String,
                      StepFormatters.isValidISODate(date),
                      let stepsNum = row[1] as? NSNumber else {
                    parsed.failed += 1
                    continue
                }
                let steps = stepsNum.intValue
                if steps >= 0 {
                    parsed.entries.append((date, steps))
                } else {
                    parsed.failed += 1
                }
            }
        }

        if let hourly = obj["hourly"] as? [String: Any] {
            let slotMinutes = (hourly["slotMinutes"] as? NSNumber)?.intValue
            if slotMinutes != StepsDatabase.slotMinutes {
                parsed.failed += 1
            } else {
                if let rawSlots = hourly["slots"] as? [[Any]] {
                    for group in rawSlots {
                        guard group.count >= 2, let date = group[0] as? String, StepFormatters.isValidISODate(date),
                              let pairs = group[1] as? [[Any]] else {
                            parsed.failed += 1
                            continue
                        }
                        for pair in pairs {
                            guard pair.count >= 2,
                                  let slot = (pair[0] as? NSNumber)?.intValue,
                                  let steps = (pair[1] as? NSNumber)?.intValue else {
                                parsed.failed += 1
                                continue
                            }
                            if slot >= 0 && slot < StepsDatabase.slotCount && steps > 0 {
                                parsed.slots.append((date, slot, steps))
                            } else {
                                parsed.failed += 1
                            }
                        }
                    }
                }
                if let rawAdjust = hourly["adjust"] as? [[Any]] {
                    for group in rawAdjust {
                        guard group.count >= 2, let date = group[0] as? String, StepFormatters.isValidISODate(date),
                              let pairs = group[1] as? [[Any]] else {
                            parsed.failed += 1
                            continue
                        }
                        for pair in pairs {
                            guard pair.count >= 2,
                                  let minute = (pair[0] as? NSNumber)?.intValue,
                                  let delta = (pair[1] as? NSNumber)?.intValue else {
                                parsed.failed += 1
                                continue
                            }
                            if minute >= 0 && minute <= 1440 {
                                parsed.adjustments.append((date, minute, delta))
                            } else {
                                parsed.failed += 1
                            }
                        }
                    }
                }
            }
        }

        if let settingsRaw = obj["settings"] as? [[String: Any]] {
            for s in settingsRaw {
                guard let key = s["key"] as? String,
                      let type = s["type"] as? String,
                      let rawVal = s["value"] else { continue }
                if key.count > Self.settingsKeyMaxLength { continue }
                guard key.range(of: "^[A-Za-z0-9_]+$", options: .regularExpression) != nil else { continue }
                if AppPreferences.exportExcludedKeys.contains(key) { continue }
                let parsedVal: SettingValue?
                switch type {
                case "bool":
                    parsedVal = (rawVal as? NSNumber).map { .bool($0.boolValue) }
                case "int":
                    if let n = rawVal as? NSNumber {
                        parsedVal = .int(n.intValue)
                    } else if let str = rawVal as? String, let i = Int(str) {
                        parsedVal = .int(i)
                    } else {
                        parsedVal = nil
                    }
                case "long":
                    if let n = rawVal as? NSNumber {
                        parsedVal = .long(n.int64Value)
                    } else if let str = rawVal as? String, let l = Int64(str) {
                        parsedVal = .long(l)
                    } else {
                        parsedVal = nil
                    }
                case "float":
                    if let n = rawVal as? NSNumber {
                        parsedVal = .float(n.doubleValue)
                    } else if let str = rawVal as? String, let d = Double(str) {
                        parsedVal = .float(d)
                    } else {
                        parsedVal = nil
                    }
                case "string":
                    parsedVal = (rawVal as? String).map { .string($0) }
                case "stringset":
                    if let arr = rawVal as? [String] {
                        parsedVal = .stringSet(arr)
                    } else {
                        parsedVal = nil
                    }
                default:
                    parsedVal = nil
                }
                guard let pv = parsedVal else {
                    parsed.failed += 1
                    continue
                }
                if key == "day_start_hour" {
                    guard type == "int", let v = pv.intValue, StepFormatters.dayStartPresets.contains(v) else {
                        parsed.failed += 1
                        continue
                    }
                }
                if type == "float", let d = pv.floatValue, !d.isFinite {
                    parsed.failed += 1
                    continue
                }
                parsed.settings.append(ExportedSetting(key: key, type: type, value: pv))
            }
        }

        database.replaceAllFromBackup(
            entries: parsed.entries,
            slots: parsed.slots,
            adjustments: parsed.adjustments
        )
        preferences.restoreSettingsFromBackup(parsed.settings)
        var effective: [String: Int] = [:]
        for (date, steps) in parsed.entries { effective[date] = steps }
        return finishImport(rows: parsed.entries.count, failed: parsed.failed) { date in
            effective[date] ?? 0
        }
    }

    private func finishImport(
        rows: Int,
        failed: Int,
        todayStepsFor: (String) -> Int
    ) -> BackupImportOutcome {
        preferences.refreshDayStartRule()
        let today = StepFormatters.todayDateString(rule: preferences.dayStartRule)
        let importedTodaySteps = todayStepsFor(today)
        let total = Int64(clamping: database.getSumSteps("2000-01-01", "9999-12-31"))
        preferences.steps = importedTodaySteps
        preferences.date = today
        preferences.lastNotifiedMilestone = StepFormatters.milestones.last(where: { $0 <= total }) ?? 0
        preferences.baseTotalSteps = max(0, total - Int64(importedTodaySteps))
        return .imported(rows: rows, failed: failed, todaySteps: importedTodaySteps)
    }

    private func parseImportDate(_ raw: String) -> String? {
        if StepFormatters.isValidISODate(raw) { return raw }
        if let ts = Int64(raw), ts > 0 {
            return StepFormatters.snapTimestampToDate(ts)
        }
        return nil
    }
}
