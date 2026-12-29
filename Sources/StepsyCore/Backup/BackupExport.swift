// SPDX-License-Identifier: GPL-3.0-only
// Backup/BackupExport.swift - Full JSON backup and legacy CSV export matching BackupExport.kt.

import Foundation

public enum BackupExport {
    public static let formatId = "stepsy-backup"
    public static let formatVersion = 1

    public static func writeFull(
        database: StepDatabaseProtocol,
        preferences: AppPreferences,
        appVersion: String = "1.0.0",
        appBuild: Int = 1,
        now: Date = Date()
    ) -> Data {
        var root: [String: Any] = [:]
        root["format"] = formatId
        root["version"] = formatVersion
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        root["created"] = iso.string(from: now)
        root["app"] = [
            "name": appVersion,
            "code": appBuild,
        ]

        var historyArray: [[Any]] = []
        if let first = database.firstEntry, let last = database.lastEntry {
            for entry in database.getEntries(minDate: first, maxDate: last) {
                historyArray.append([entry.date, entry.steps])
            }
        }
        root["history"] = historyArray

        var hourly: [String: Any] = [:]
        hourly["slotMinutes"] = StepsDatabase.slotMinutes

        var slotsArray: [[Any]] = []
        var slotsDate: String?
        var slotsDayValues: [[Int]] = []
        for row in database.loadSlotsAll() {
            if row.date != slotsDate {
                if let sd = slotsDate {
                    slotsArray.append([sd, slotsDayValues])
                }
                slotsDate = row.date
                slotsDayValues = []
            }
            slotsDayValues.append([row.slot, row.steps])
        }
        if let sd = slotsDate {
            slotsArray.append([sd, slotsDayValues])
        }
        hourly["slots"] = slotsArray

        var adjustArray: [[Any]] = []
        var adjustDate: String?
        var adjustDayValues: [[Int]] = []
        for row in database.loadAdjustAll() {
            if row.date != adjustDate {
                if let ad = adjustDate {
                    adjustArray.append([ad, adjustDayValues])
                }
                adjustDate = row.date
                adjustDayValues = []
            }
            adjustDayValues.append([row.minute, row.delta])
        }
        if let ad = adjustDate {
            adjustArray.append([ad, adjustDayValues])
        }
        hourly["adjust"] = adjustArray
        root["hourly"] = hourly

        var settingsArray: [[String: Any]] = []
        for setting in preferences.exportSettingsSnapshot() {
            var obj: [String: Any] = [
                "key": setting.key,
                "type": setting.type,
            ]
            switch setting.value {
            case .bool(let b): obj["value"] = b
            case .int(let i): obj["value"] = i
            case .long(let l): obj["value"] = l
            case .float(let d): obj["value"] = d
            case .string(let s): obj["value"] = s
            case .stringSet(let arr): obj["value"] = arr
            }
            settingsArray.append(obj)
        }
        root["settings"] = settingsArray

        return (try? JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }

    public static func writeCsv(database: StepDatabaseProtocol) -> String {
        var lines = ""
        if let first = database.firstEntry, let last = database.lastEntry {
            for entry in database.getEntries(minDate: first, maxDate: last) {
                lines += "\(entry.date),\(entry.steps)\r\n"
            }
        }
        return lines
    }
}
