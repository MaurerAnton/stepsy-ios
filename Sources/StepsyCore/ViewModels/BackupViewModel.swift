// SPDX-License-Identifier: GPL-3.0-only
// ViewModels/BackupViewModel.swift - Backup export/import UI coordination, scheduling state, and file handling.

import Foundation
import Combine

@MainActor
public final class BackupViewModel: ObservableObject {
    private let env: AppEnvironment
    private let nowProvider: () -> Date

    @Published public var frequency: Int = 0
    @Published public var retention: Int = 5
    @Published public var locationDisplayPath: String? = nil
    @Published public var nextBackupDateText: String? = nil
    @Published public var toastMessage: String?
    @Published public var toastIsError: Bool = false
    @Published public var showFrequencyDialog: Bool = false
    @Published public var pendingImportData: Data?
    @Published public var pendingImportFormat: BackupFormat = .full

    public init(env: AppEnvironment, nowProvider: @escaping () -> Date = { Date() }) {
        self.env = env
        self.nowProvider = nowProvider
    }

    public func load() {
        let p = env.preferences
        self.frequency = p.backupFrequency
        self.retention = p.backupRetention
        self.locationDisplayPath = p.backupLocationUri.flatMap { uri in
            let trimmed = uri.replacingOccurrences(of: "folder://", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            return trimmed.isEmpty ? nil : trimmed
        }
        updateNextBackupText()
    }

    public var frequencyOptions: [(value: Int, label: String)] {
        BackupFrequencyPreset.options
    }

    public var frequencyLabel: String {
        BackupFrequencyPreset.label(for: frequency)
    }

    public var retentionOptions: [(value: Int, label: String)] {
        BackupRetentionPreset.presets
    }

    public var locationSummary: String {
        locationDisplayPath ?? "Not set"
    }

    public var frequencySummary: String {
        if let next = nextBackupDateText {
            return "\(frequencyLabel) · \(next)"
        }
        return frequencyLabel
    }

    public var locationSet: Bool {
        env.preferences.backupLocationUri != nil
    }

    public func updateNextBackupText() {
        let nextMs = env.backupPrefsStore.nextBackupTime
        if frequency > 0 && locationSet && nextMs > 0 {
            let df = DateFormatter()
            df.dateFormat = env.preferences.dateFormatString
            let tf = DateFormatter()
            tf.dateFormat = "HH:mm"
            let d = Date(timeIntervalSince1970: Double(nextMs) / 1000.0)
            self.nextBackupDateText = "\(df.string(from: d)) \(tf.string(from: d))"
        } else {
            self.nextBackupDateText = nil
        }
    }

    public func setLocation(_ uri: String?) {
        if let u = uri {
            env.preferences.backupLocationUri = u
            load()
        } else {
            env.preferences.backupLocationUri = nil
            env.preferences.backupFrequency = 0
            self.frequency = 0
            self.locationDisplayPath = nil
            self.nextBackupDateText = nil
            env.backupPrefsStore.nextBackupTime = 0
        }
    }

    public func setFrequency(_ value: Int) {
        env.preferences.backupFrequency = value
        self.frequency = value
        let nowMs = Int64(nowProvider().timeIntervalSince1970 * 1000.0)
        if value > 0 && locationSet {
            let nextMs = BackupScheduler.nextBackupTimestampMs(
                intervalDays: value,
                dayStartHour: env.preferences.dayStartHour,
                nowMs: nowMs
            )
            env.backupPrefsStore.nextBackupTime = nextMs
        } else {
            env.backupPrefsStore.nextBackupTime = 0
        }
        updateNextBackupText()
        showFrequencyDialog = false
    }

    public func setRetention(_ value: Int) {
        env.preferences.backupRetention = value
        self.retention = value
        if frequency > 0, let dir = backupDirectoryURL {
            _ = env.backupScheduler.pruneOldBackups(in: dir)
        }
    }

    public var backupDirectoryURL: URL? {
        guard let uri = env.preferences.backupLocationUri, !uri.isEmpty else { return nil }
        return URL(fileURLWithPath: uri)
    }

    public func exportFullJSON() -> Data {
        BackupExport.writeFull(database: env.database, preferences: env.preferences, now: nowProvider())
    }

    public func exportLegacyCSV() -> String {
        BackupExport.writeCsv(database: env.database)
    }

    public func performManualFullBackup(to url: URL) -> Bool {
        if let uri = env.preferences.backupLocationUri, uri.isEmpty {
            env.preferences.backupLocationUri = url.deletingLastPathComponent().path
        }
        do {
            let data = exportFullJSON()
            try data.write(to: url, options: .atomic)
            showToast("Manual backup successful", isError: false)
            return true
        } catch {
            showToast("Cannot open file", isError: true)
            return false
        }
    }

    public func performManualCsvExport(to url: URL) -> Bool {
        do {
            let csv = exportLegacyCSV()
            try csv.data(using: .utf8)?.write(to: url, options: .atomic)
            showToast("Manual backup successful", isError: false)
            return true
        } catch {
            showToast("Cannot open file", isError: true)
            return false
        }
    }

    public func inspectImportFile(data: Data) {
        let format = env.backupImport.detectFormat(data: data)
        switch format {
        case .full, .csv, .path, .paseo:
            pendingImportData = data
            pendingImportFormat = format
        case .unsupported:
            showToast("This backup was created using a newer version of Stepsy. Update the app and try again.", isError: true)
        case .invalid:
            showToast("This file is invalid", isError: true)
        }
    }

    public var importWarningMessage: String {
        if pendingImportFormat == .full {
            return "This will replace all your data, settings, and hourly data with the backup data."
        }
        return "This will replace your step history with the contents of the backup file and clear hourly data."
    }

    @discardableResult
    public func confirmPendingImport() -> BackupImportOutcome? {
        guard let data = pendingImportData else { return nil }
        pendingImportData = nil
        let outcome = env.backupImport.importAndReplace(data: data)
        env.reportDataStore.invalidate()
        env.motionEngine.bootstrap()
        switch outcome {
        case .imported(let rows, let failed, let todaySteps):
            let note = todaySteps > 0 ? "Today's steps set to \(todaySteps)." : ""
            showToast("Imported \(rows) entries (\(failed) failed). \(note)", isError: false)
            env.preferences.hourlyBreakdown = true
            load()
        case .unsupported:
            showToast("This backup was created using a newer version of Stepsy. Update the app and try again.", isError: true)
        case .failed:
            showToast("Cannot open file", isError: true)
        }
        return outcome
    }

    public func runImmediateBackupIfConfigured() -> BackupExecutionResult? {
        guard frequency > 0, let dir = backupDirectoryURL else { return nil }
        let res = env.backupScheduler.runTask(mode: .backupAndCleanup, directoryURL: dir, now: nowProvider())
        if case .success = res {
            showToast("Manual backup successful", isError: false)
            let nowMs = Int64(nowProvider().timeIntervalSince1970 * 1000.0)
            env.backupPrefsStore.nextBackupTime = BackupScheduler.nextBackupTimestampMs(
                intervalDays: frequency,
                dayStartHour: env.preferences.dayStartHour,
                nowMs: nowMs
            )
            updateNextBackupText()
        } else {
            showToast("Cannot open file", isError: true)
        }
        return res
    }

    private func showToast(_ msg: String, isError: Bool) {
        toastMessage = msg
        toastIsError = isError
    }
}
