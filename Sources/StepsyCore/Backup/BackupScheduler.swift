// SPDX-License-Identifier: GPL-3.0-only
// Backup/BackupScheduler.swift - Auto-backup scheduling math, retention pruning, and local directory backup manager.

import Foundation

public enum BackupTaskMode: String, Sendable {
    case cleanup
    case backup
    case backupAndCleanup
}

public enum BackupExecutionResult: Equatable, Sendable {
    case success(createdFile: String?)
    case failed(reason: String)
}

public final class BackupScheduler {
    private let preferences: AppPreferences
    private let database: StepDatabaseProtocol

    public init(preferences: AppPreferences, database: StepDatabaseProtocol) {
        self.preferences = preferences
        self.database = database
    }

    /// Computes delay in milliseconds until the next scheduled backup relative to `nowMs`.
    public static func calculateNextBackupDelayMs(
        intervalDays: Int,
        dayStartHour: Int,
        nowMs: Int64,
        timeZone: TimeZone = .current
    ) -> Int64 {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let nowDate = Date(timeIntervalSince1970: Double(nowMs) / 1000.0)
        var comps = cal.dateComponents([.year, .month, .day], from: nowDate)
        comps.hour = dayStartHour
        comps.minute = 0
        comps.second = 0
        guard var nextDate = cal.date(from: comps) else { return 0 }
        if nextDate.timeIntervalSince1970 * 1000.0 <= Double(nowMs) {
            nextDate = cal.date(byAdding: .day, value: 1, to: nextDate) ?? nextDate.addingTimeInterval(86400)
        }
        if intervalDays > 1 {
            nextDate = cal.date(byAdding: .day, value: intervalDays - 1, to: nextDate) ?? nextDate
        }
        let nextMs = Int64(nextDate.timeIntervalSince1970 * 1000.0)
        return max(0, nextMs - nowMs)
    }

    public static func nextBackupTimestampMs(
        intervalDays: Int,
        dayStartHour: Int,
        nowMs: Int64,
        timeZone: TimeZone = .current
    ) -> Int64 {
        nowMs + calculateNextBackupDelayMs(
            intervalDays: intervalDays,
            dayStartHour: dayStartHour,
            nowMs: nowMs,
            timeZone: timeZone
        )
    }

    public static func nextBackupFilename(now: Date = Date()) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyyMMdd-HHmmss"
        return "stepsy_\(df.string(from: now)).json"
    }

    public func performBackup(
        to directoryURL: URL,
        now: Date = Date()
    ) -> BackupExecutionResult {
        if preferences.backupFrequency == 0 {
            return .success(createdFile: nil)
        }
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: directoryURL.path, isDirectory: &isDir), isDir.boolValue else {
            return .failed(reason: "Backup directory does not exist")
        }
        guard fm.isWritableFile(atPath: directoryURL.path) else {
            return .failed(reason: "Cannot write to backup directory")
        }
        let filename = Self.nextBackupFilename(now: now)
        let fileURL = directoryURL.appendingPathComponent(filename)
        let payload = BackupExport.writeFull(database: database, preferences: preferences, now: now)
        do {
            try payload.write(to: fileURL, options: .atomic)
            return .success(createdFile: filename)
        } catch {
            return .failed(reason: error.localizedDescription)
        }
    }

    @discardableResult
    public func pruneOldBackups(in directoryURL: URL) -> [String] {
        let retention = preferences.backupRetention
        if retention <= 0 { return [] }
        let fm = FileManager.default
        guard let contents = try? fm.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) else {
            return []
        }
        struct BackupItem {
            let url: URL
            let timestamp: Int64
            let ext: String
        }
        var pools: [String: [BackupItem]] = ["json": [], "csv": []]
        let dfTime = DateFormatter()
        dfTime.locale = Locale(identifier: "en_US_POSIX")
        dfTime.dateFormat = "yyyyMMdd-HHmmss"
        let dfDay = DateFormatter()
        dfDay.locale = Locale(identifier: "en_US_POSIX")
        dfDay.dateFormat = "yyyyMMdd"

        for url in contents {
            let name = url.lastPathComponent
            guard name.hasPrefix("stepsy_") else { continue }
            let ext: String
            if name.hasSuffix(".csv") {
                ext = "csv"
            } else if name.hasSuffix(".json") {
                ext = "json"
            } else {
                continue
            }
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            let stamp = String(name.dropFirst("stepsy_".count).dropLast(ext.count + 1))
            var ts: Int64 = 0
            if stamp.contains("-"), let d = dfTime.date(from: stamp) {
                ts = Int64(d.timeIntervalSince1970 * 1000.0)
            } else if let d = dfDay.date(from: stamp) {
                ts = Int64(d.timeIntervalSince1970 * 1000.0)
            }
            pools[ext, default: []].append(BackupItem(url: url, timestamp: ts, ext: ext))
        }

        var deleted: [String] = []
        for (_, items) in pools {
            let sorted = items.sorted { $0.timestamp > $1.timestamp }
            if sorted.count > retention {
                for old in sorted.dropFirst(retention) {
                    if (try? fm.removeItem(at: old.url)) != nil {
                        deleted.append(old.url.lastPathComponent)
                    }
                }
            }
        }
        return deleted
    }

    public func runTask(mode: BackupTaskMode, directoryURL: URL, now: Date = Date()) -> BackupExecutionResult {
        if preferences.backupFrequency == 0 && mode != .cleanup {
            return .success(createdFile: nil)
        }
        guard let dir = directoryURL as URL? else {
            return .failed(reason: "Missing backup location")
        }
        switch mode {
        case .cleanup:
            _ = pruneOldBackups(in: dir)
            return .success(createdFile: nil)
        case .backup:
            return performBackup(to: dir, now: now)
        case .backupAndCleanup:
            let res = performBackup(to: dir, now: now)
            if case .success = res {
                _ = pruneOldBackups(in: dir)
            }
            return res
        }
    }
}

public final class BackupPrefsStore {
    private let defaults: UserDefaults
    private let key = "next_backup_time"

    public init(suiteName: String = "com.maureranton.stepsy.backup_prefs") {
        self.defaults = UserDefaults(suiteName: suiteName) ?? .standard
    }

    public var nextBackupTime: Int64 {
        get { Int64(defaults.double(forKey: key)) }
        set { defaults.set(Double(newValue), forKey: key) }
    }
}
