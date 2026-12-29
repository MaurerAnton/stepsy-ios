// SPDX-License-Identifier: GPL-3.0-only
// Util/Database.swift - SQLite step history, hourly slots, and adjustment persistence engine.

import Foundation
import SQLite3

public enum DatabaseError: Error, LocalizedError {
    case openFailed(String)
    case executeFailed(String)
    case prepareFailed(String)
    case stepFailed(String)

    public var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "Could not open database: \(msg)"
        case .executeFailed(let msg): return "SQL execution failed: \(msg)"
        case .prepareFailed(let msg): return "SQL prepare failed: \(msg)"
        case .stepFailed(let msg): return "SQL step failed: \(msg)"
        }
    }
}

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public final class StepsDatabase {
    public static let databaseName = "Stepsy.sqlite"
    public static let databaseVersion = 2
    public static let slotMinutes = 60
    public static let slotCount = 1440 / 60

    private let queue = DispatchQueue(label: "com.maureranton.stepsy.database", qos: .userInitiated)
    private var db: OpaquePointer?
    private let changesLock = NSLock()
    private var _changeStamp: Int64 = 0
    public var todayProvider: () -> String

    public var changeStamp: Int64 {
        changesLock.lock()
        defer { changesLock.unlock() }
        return _changeStamp
    }

    private func bumpStamp() {
        changesLock.lock()
        _changeStamp += 1
        changesLock.unlock()
    }

    private func touch(_ date: String?) {
        if date == nil || (date ?? "") < todayProvider() {
            bumpStamp()
        }
    }

    public init(path: String, todayProvider: @escaping () -> String = { StepFormatters.dateString(from: Date()) }) throws {
        self.todayProvider = todayProvider
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        if sqlite3_open_v2(path, &handle, flags, nil) != SQLITE_OK {
            let msg = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            if let h = handle { sqlite3_close(h) }
            throw DatabaseError.openFailed(msg)
        }
        self.db = handle
        try setupSchema()
    }

    public static func makeInMemory(todayProvider: @escaping () -> String = { StepFormatters.dateString(from: Date()) }) throws -> StepsDatabase {
        try StepsDatabase(path: ":memory:", todayProvider: todayProvider)
    }

    public static func makeDefault(todayProvider: @escaping () -> String = { StepFormatters.dateString(from: Date()) }) throws -> StepsDatabase {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let url = dir.appendingPathComponent(databaseName)
        return try StepsDatabase(path: url.path, todayProvider: todayProvider)
    }

    deinit {
        if let handle = db {
            sqlite3_close(handle)
        }
    }

    private func setupSchema() throws {
        try execute("""
            CREATE TABLE IF NOT EXISTS History (
                date TEXT PRIMARY KEY,
                stepsy INT NOT NULL
            )
            """)
        try execute("""
            CREATE TABLE IF NOT EXISTS Slots (
                date TEXT NOT NULL,
                slot INTEGER NOT NULL,
                steps INTEGER NOT NULL,
                PRIMARY KEY(date, slot)
            ) WITHOUT ROWID
            """)
        try execute("""
            CREATE TABLE IF NOT EXISTS Adjust (
                date TEXT NOT NULL,
                minute INTEGER NOT NULL,
                delta INTEGER NOT NULL
            )
            """)
        try execute("CREATE INDEX IF NOT EXISTS Adjust_date ON Adjust(date)")
    }

    // MARK: - Low-level Helpers

    private func execute(_ sql: String) throws {
        guard let handle = db else { throw DatabaseError.executeFailed("closed") }
        var errPtr: UnsafeMutablePointer<CChar>?
        let rc = sqlite3_exec(handle, sql, nil, nil, &errPtr)
        if rc != SQLITE_OK {
            let msg = errPtr.map { String(cString: $0) } ?? "code \(rc)"
            if let p = errPtr { sqlite3_free(p) }
            throw DatabaseError.executeFailed(msg)
        }
    }

    private func querySingleInt64(_ sql: String, args: [String] = []) -> Int64? {
        queue.sync {
            guard let handle = db else { return nil }
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return nil
            }
            defer { sqlite3_finalize(s) }
            bindArgs(s, args)
            if sqlite3_step(s) == SQLITE_ROW {
                if sqlite3_column_type(s, 0) == SQLITE_NULL { return nil }
                return sqlite3_column_int64(s, 0)
            }
            return nil
        }
    }

    private func querySingleString(_ sql: String, args: [String] = []) -> String? {
        queue.sync {
            guard let handle = db else { return nil }
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return nil
            }
            defer { sqlite3_finalize(s) }
            bindArgs(s, args)
            if sqlite3_step(s) == SQLITE_ROW {
                if sqlite3_column_type(s, 0) == SQLITE_NULL { return nil }
                return sqlite3_column_text(s, 0).map { String(cString: $0) }
            }
            return nil
        }
    }

    private func bindArgs(_ stmt: OpaquePointer, _ args: [String]) {
        for (idx, arg) in args.enumerated() {
            let pos = Int32(idx + 1)
            sqlite3_bind_text(stmt, pos, arg, -1, SQLITE_TRANSIENT)
        }
    }

    private func runWrite(_ block: () throws -> Void) throws {
        try queue.sync {
            try block()
        }
    }

    // MARK: - History Queries (Package-level mirrors of Database.kt)

    public var firstEntry: String? {
        querySingleString("SELECT min(date) FROM History WHERE date > ?", args: [""])
    }

    public var lastEntry: String? {
        querySingleString("SELECT max(date) FROM History WHERE date > ?", args: [""])
    }

    public func avgSteps(minDate: String, maxDate: String) -> Int {
        let val = querySingleInt64(
            "SELECT avg(stepsy) FROM History WHERE date >= ? AND date <= ?",
            args: [minDate, maxDate]
        ) ?? 0
        return Int(val)
    }

    public func getSumSteps(_ minDate: String, _ maxDate: String) -> Int {
        let val = querySingleInt64(
            "SELECT sum(stepsy) FROM History WHERE date >= ? AND date <= ?",
            args: [minDate, maxDate]
        ) ?? 0
        return Int(clamping: val)
    }

    public func totalStepsExcluding(_ excludeDate: String) -> Int64 {
        querySingleInt64(
            "SELECT sum(stepsy) FROM History WHERE date <> ?",
            args: [excludeDate]
        ) ?? 0
    }

    public func getEntries(minDate: String?, maxDate: String?) -> [HistoryEntry] {
        queue.sync {
            guard let handle = db else { return [] }
            var out: [HistoryEntry] = []
            var stmt: OpaquePointer?
            let sql = "SELECT date, stepsy FROM History WHERE date >= ? AND date <= ? ORDER BY date ASC"
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return []
            }
            defer { sqlite3_finalize(s) }
            bindArgs(s, [minDate ?? "", maxDate ?? "9999-12-31"])
            while sqlite3_step(s) == SQLITE_ROW {
                let dateStr = sqlite3_column_text(s, 0).map { String(cString: $0) } ?? ""
                let steps = Int(sqlite3_column_int64(s, 1))
                out.append(HistoryEntry(date: dateStr, steps: steps))
            }
            return out
        }
    }

    public func addEntry(date: String, steps: Int) {
        try? runWrite {
            guard let handle = db else { return }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(handle, "INSERT OR REPLACE INTO History (date, stepsy) VALUES (?, ?)", -1, &stmt, nil) == SQLITE_OK,
               let s = stmt {
                bindArgs(s, [date])
                sqlite3_bind_int64(s, 2, Int64(steps))
                sqlite3_step(s)
                sqlite3_finalize(s)
            }
        }
        touch(date)
    }

    public func loadDaySteps(minDate: String, beforeDate: String) -> [(String, Int)] {
        queue.sync {
            guard let handle = db else { return [] }
            var rows: [(String, Int)] = []
            var stmt: OpaquePointer?
            let sql = "SELECT date, stepsy FROM History WHERE date >= ? AND date < ? ORDER BY date ASC"
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return []
            }
            defer { sqlite3_finalize(s) }
            bindArgs(s, [minDate, beforeDate])
            while sqlite3_step(s) == SQLITE_ROW {
                let date = sqlite3_column_text(s, 0).map { String(cString: $0) } ?? ""
                let steps = Int(sqlite3_column_int64(s, 1))
                rows.append((date, steps))
            }
            return rows
        }
    }

    // MARK: - Hourly Slots & Adjustments

    public func loadDayParts(minDate: String, maxDate: String) -> [DayPartRow] {
        queue.sync {
            guard let handle = db else { return [] }
            let per = Self.slotCount / 4
            let sums = (0..<4).map { "SUM(CASE WHEN slot / \(per) = \($0) THEN steps ELSE 0 END)" }.joined(separator: ", ")
            let sql = "SELECT date, \(sums), SUM(steps) FROM Slots WHERE date >= ? AND date <= ? GROUP BY date ORDER BY date ASC"
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return []
            }
            defer { sqlite3_finalize(s) }
            bindArgs(s, [minDate, maxDate])
            var rows: [DayPartRow] = []
            while sqlite3_step(s) == SQLITE_ROW {
                let date = sqlite3_column_text(s, 0).map { String(cString: $0) } ?? ""
                var parts: [Int] = []
                for i in 0..<5 {
                    parts.append(Int(sqlite3_column_int64(s, Int32(i + 1))))
                }
                rows.append(DayPartRow(date: date, parts: parts))
            }
            return rows
        }
    }

    public func loadSlots(date: String) -> [Int] {
        queue.sync {
            guard let handle = db else { return [Int](repeating: 0, count: Self.slotCount) }
            var slots = [Int](repeating: 0, count: Self.slotCount)
            var stmt: OpaquePointer?
            let sql = "SELECT slot, steps FROM Slots WHERE date = ?"
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return slots
            }
            defer { sqlite3_finalize(s) }
            bindArgs(s, [date])
            while sqlite3_step(s) == SQLITE_ROW {
                let slot = Int(sqlite3_column_int64(s, 0))
                let steps = Int(sqlite3_column_int64(s, 1))
                if slot >= 0 && slot < Self.slotCount {
                    slots[slot] = steps
                }
            }
            return slots
        }
    }

    public func saveSlots(date: String, slots: [Int], dirtyMask: UInt64) {
        try? runWrite {
            guard let handle = db else { return }
            try execute("BEGIN TRANSACTION")
            for slot in 0..<Self.slotCount {
                if (dirtyMask & (1 << UInt64(slot))) == 0 { continue }
                let steps = slot < slots.count ? slots[slot] : 0
                if steps > 0 {
                    var stmt: OpaquePointer?
                    if sqlite3_prepare_v2(handle, "INSERT OR REPLACE INTO Slots (date, slot, steps) VALUES (?, ?, ?)", -1, &stmt, nil) == SQLITE_OK,
                       let s = stmt {
                        bindArgs(s, [date])
                        sqlite3_bind_int64(s, 2, Int64(slot))
                        sqlite3_bind_int64(s, 3, Int64(steps))
                        sqlite3_step(s)
                        sqlite3_finalize(s)
                    }
                } else {
                    var stmt: OpaquePointer?
                    if sqlite3_prepare_v2(handle, "DELETE FROM Slots WHERE date = ? AND slot = ?", -1, &stmt, nil) == SQLITE_OK,
                       let s = stmt {
                        bindArgs(s, [date])
                        sqlite3_bind_int64(s, 2, Int64(slot))
                        sqlite3_step(s)
                        sqlite3_finalize(s)
                    }
                }
            }
            try execute("COMMIT")
        }
        touch(date)
    }

    public func addAdjust(date: String, minute: Int, delta: Int) {
        try? runWrite {
            guard let handle = db else { return }
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(handle, "INSERT INTO Adjust (date, minute, delta) VALUES (?, ?, ?)", -1, &stmt, nil) == SQLITE_OK,
               let s = stmt {
                bindArgs(s, [date])
                sqlite3_bind_int64(s, 2, Int64(minute))
                sqlite3_bind_int64(s, 3, Int64(delta))
                sqlite3_step(s)
                sqlite3_finalize(s)
            }
        }
        touch(date)
    }

    public func hasSlots(date: String) -> Bool {
        querySingleInt64("SELECT 1 FROM Slots WHERE date = ? LIMIT 1", args: [date]) != nil
    }

    public func firstHourlyDate() -> String? {
        querySingleString("SELECT MIN(date) FROM Slots")
    }

    public func loadAdjust(date: String) -> [StepAdjustment] {
        queue.sync {
            guard let handle = db else { return [] }
            var out: [StepAdjustment] = []
            var stmt: OpaquePointer?
            let sql = "SELECT minute, delta FROM Adjust WHERE date = ? ORDER BY minute ASC"
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return []
            }
            defer { sqlite3_finalize(s) }
            bindArgs(s, [date])
            while sqlite3_step(s) == SQLITE_ROW {
                out.append(StepAdjustment(
                    minute: Int(sqlite3_column_int64(s, 0)),
                    delta: Int(sqlite3_column_int64(s, 1))
                ))
            }
            return out
        }
    }

    public func loadSlotsRange(minDate: String, maxDate: String) -> [SlotDayRecord] {
        queue.sync {
            guard let handle = db else { return [] }
            var days: [SlotDayRecord] = []
            var currentDate: String?
            var currentSlots: [Int]?
            var stmt: OpaquePointer?
            let sql = "SELECT date, slot, steps FROM Slots WHERE date >= ? AND date <= ? ORDER BY date ASC, slot ASC"
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return []
            }
            defer { sqlite3_finalize(s) }
            bindArgs(s, [minDate, maxDate])
            while sqlite3_step(s) == SQLITE_ROW {
                let date = sqlite3_column_text(s, 0).map { String(cString: $0) } ?? ""
                let slot = Int(sqlite3_column_int64(s, 1))
                let steps = Int(sqlite3_column_int64(s, 2))
                if date != currentDate {
                    if let cd = currentDate, let cs = currentSlots {
                        days.append(SlotDayRecord(date: cd, slots: cs))
                    }
                    currentDate = date
                    currentSlots = [Int](repeating: 0, count: Self.slotCount)
                }
                if slot >= 0 && slot < Self.slotCount {
                    currentSlots?[slot] = steps
                }
            }
            if let cd = currentDate, let cs = currentSlots {
                days.append(SlotDayRecord(date: cd, slots: cs))
            }
            return days
        }
    }

    public func clearDay(date: String) {
        try? runWrite {
            try execute("DELETE FROM Slots WHERE date = '\(date.replacingOccurrences(of: "'", with: "''"))'")
            try execute("DELETE FROM Adjust WHERE date = '\(date.replacingOccurrences(of: "'", with: "''"))'")
        }
        touch(date)
    }

    public func clearAllHourly() {
        try? runWrite {
            try execute("DELETE FROM Slots")
            try execute("DELETE FROM Adjust")
        }
        touch(nil)
    }

    public func loadSlotsAll() -> [SlotEntry] {
        queue.sync {
            guard let handle = db else { return [] }
            var rows: [SlotEntry] = []
            var stmt: OpaquePointer?
            let sql = "SELECT date, slot, steps FROM Slots ORDER BY date ASC, slot ASC"
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return []
            }
            defer { sqlite3_finalize(s) }
            while sqlite3_step(s) == SQLITE_ROW {
                let date = sqlite3_column_text(s, 0).map { String(cString: $0) } ?? ""
                let slot = Int(sqlite3_column_int64(s, 1))
                let steps = Int(sqlite3_column_int64(s, 2))
                rows.append(SlotEntry(date: date, slot: slot, steps: steps))
            }
            return rows
        }
    }

    public func loadAdjustAll() -> [AdjustmentEntry] {
        queue.sync {
            guard let handle = db else { return [] }
            var rows: [AdjustmentEntry] = []
            var stmt: OpaquePointer?
            let sql = "SELECT date, minute, delta FROM Adjust ORDER BY date ASC, rowid ASC"
            guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK, let s = stmt else {
                return []
            }
            defer { sqlite3_finalize(s) }
            while sqlite3_step(s) == SQLITE_ROW {
                let date = sqlite3_column_text(s, 0).map { String(cString: $0) } ?? ""
                let minute = Int(sqlite3_column_int64(s, 1))
                let delta = Int(sqlite3_column_int64(s, 2))
                rows.append(AdjustmentEntry(date: date, minute: minute, delta: delta))
            }
            return rows
        }
    }

    public func replaceAllFromBackup(
        entries: [(String, Int)],
        slots: [(String, Int, Int)],
        adjustments: [(String, Int, Int)]
    ) {
        try? runWrite {
            guard let handle = db else { return }
            try execute("BEGIN TRANSACTION")
            try execute("DELETE FROM History")
            try execute("DELETE FROM Slots")
            try execute("DELETE FROM Adjust")
            for (date, steps) in entries {
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(handle, "INSERT OR REPLACE INTO History (date, stepsy) VALUES (?, ?)", -1, &stmt, nil) == SQLITE_OK,
                   let s = stmt {
                    bindArgs(s, [date])
                    sqlite3_bind_int64(s, 2, Int64(steps))
                    sqlite3_step(s)
                    sqlite3_finalize(s)
                }
            }
            for (date, slot, steps) in slots {
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(handle, "INSERT OR REPLACE INTO Slots (date, slot, steps) VALUES (?, ?, ?)", -1, &stmt, nil) == SQLITE_OK,
                   let s = stmt {
                    bindArgs(s, [date])
                    sqlite3_bind_int64(s, 2, Int64(slot))
                    sqlite3_bind_int64(s, 3, Int64(steps))
                    sqlite3_step(s)
                    sqlite3_finalize(s)
                }
            }
            for (date, minute, delta) in adjustments {
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(handle, "INSERT INTO Adjust (date, minute, delta) VALUES (?, ?, ?)", -1, &stmt, nil) == SQLITE_OK,
                   let s = stmt {
                    bindArgs(s, [date])
                    sqlite3_bind_int64(s, 2, Int64(minute))
                    sqlite3_bind_int64(s, 3, Int64(delta))
                    sqlite3_step(s)
                    sqlite3_finalize(s)
                }
            }
            try execute("COMMIT")
        }
        touch(nil)
    }

    public func clearAllAndImport(entries: [(String, Int)]) {
        clearAllAndInsert(entries: entries, slots: [:], adjustments: [])
    }

    public func clearAllAndInsert(
        entries: [(String, Int)],
        slots: [String: [Int]],
        adjustments: [(String, Int, Int)]
    ) {
        try? runWrite {
            guard let handle = db else { return }
            try execute("BEGIN TRANSACTION")
            try execute("DELETE FROM History")
            try execute("DELETE FROM Slots")
            try execute("DELETE FROM Adjust")
            for (date, steps) in entries {
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(handle, "INSERT INTO History (date, stepsy) VALUES (?, ?)", -1, &stmt, nil) == SQLITE_OK,
                   let s = stmt {
                    bindArgs(s, [date])
                    sqlite3_bind_int64(s, 2, Int64(steps))
                    sqlite3_step(s)
                    sqlite3_finalize(s)
                }
            }
            for (date, slotArray) in slots {
                for slot in 0..<Self.slotCount {
                    let steps = slot < slotArray.count ? slotArray[slot] : 0
                    if steps <= 0 { continue }
                    var stmt: OpaquePointer?
                    if sqlite3_prepare_v2(handle, "INSERT OR REPLACE INTO Slots (date, slot, steps) VALUES (?, ?, ?)", -1, &stmt, nil) == SQLITE_OK,
                       let s = stmt {
                        bindArgs(s, [date])
                        sqlite3_bind_int64(s, 2, Int64(slot))
                        sqlite3_bind_int64(s, 3, Int64(steps))
                        sqlite3_step(s)
                        sqlite3_finalize(s)
                    }
                }
            }
            for (date, minute, delta) in adjustments {
                var stmt: OpaquePointer?
                if sqlite3_prepare_v2(handle, "INSERT INTO Adjust (date, minute, delta) VALUES (?, ?, ?)", -1, &stmt, nil) == SQLITE_OK,
                   let s = stmt {
                    bindArgs(s, [date])
                    sqlite3_bind_int64(s, 2, Int64(minute))
                    sqlite3_bind_int64(s, 3, Int64(delta))
                    sqlite3_step(s)
                    sqlite3_finalize(s)
                }
            }
            try execute("COMMIT")
        }
        touch(nil)
    }

    /// Migrates a legacy v1 database whose History table used Unix millisecond timestamps
    /// into the v2 ISO date string schema.
    public func migrateFromV1TimestampTable() throws {
        let hasTimestamp = querySingleInt64("SELECT COUNT(*) FROM pragma_table_info('History') WHERE name='timestamp'") ?? 0
        let hasDate = querySingleInt64("SELECT COUNT(*) FROM pragma_table_info('History') WHERE name='date'") ?? 0
        if hasTimestamp == 0 && hasDate > 0 { return }
        guard hasTimestamp > 0 else { return }

        try runWrite {
            guard let handle = db else { return }
            try execute("CREATE TABLE IF NOT EXISTS History_new (date TEXT PRIMARY KEY, stepsy INT NOT NULL)")
            var stmt: OpaquePointer?
            guard sqlite3_prepare_v2(handle, "SELECT timestamp, stepsy FROM History", -1, &stmt, nil) == SQLITE_OK,
                  let readStmt = stmt else {
                throw DatabaseError.prepareFailed("v1 SELECT")
            }
            var legacyRows: [(Int64, Int)] = []
            while sqlite3_step(readStmt) == SQLITE_ROW {
                let ts = sqlite3_column_int64(readStmt, 0)
                let steps = Int(sqlite3_column_int64(readStmt, 1))
                legacyRows.append((ts, steps))
            }
            sqlite3_finalize(readStmt)

            for (ts, steps) in legacyRows {
                if ts <= 0 || steps < 0 { continue }
                let dateStr = StepFormatters.snapTimestampToDate(ts)
                let existing = querySingleInt64("SELECT stepsy FROM History_new WHERE date = ?", args: [dateStr]) ?? 0
                let merged = Int(existing) + steps
                var ins: OpaquePointer?
                if sqlite3_prepare_v2(handle, "INSERT OR REPLACE INTO History_new (date, stepsy) VALUES (?, ?)", -1, &ins, nil) == SQLITE_OK,
                   let s = ins {
                    bindArgs(s, [dateStr])
                    sqlite3_bind_int64(s, 2, Int64(merged))
                    sqlite3_step(s)
                    sqlite3_finalize(s)
                }
            }
            try execute("DROP TABLE History")
            try execute("ALTER TABLE History_new RENAME TO History")
        }
        bumpStamp()
    }
}

/// Database access protocol used by HomeBuilder, ReportDataStore, BackupImport/Export, and AchievementsEngine.
public protocol StepDatabaseProtocol: AnyObject {
    var changeStamp: Int64 { get }
    var firstEntry: String? { get }
    var lastEntry: String? { get }
    func avgSteps(minDate: String, maxDate: String) -> Int
    func getSumSteps(_ minDate: String, _ maxDate: String) -> Int
    func totalStepsExcluding(_ excludeDate: String) -> Int64
    func getEntries(minDate: String?, maxDate: String?) -> [HistoryEntry]
    func addEntry(date: String, steps: Int)
    func loadDaySteps(minDate: String, beforeDate: String) -> [(String, Int)]
    func loadDayParts(minDate: String, maxDate: String) -> [DayPartRow]
    func loadSlots(date: String) -> [Int]
    func saveSlots(date: String, slots: [Int], dirtyMask: UInt64)
    func addAdjust(date: String, minute: Int, delta: Int)
    func hasSlots(date: String) -> Bool
    func firstHourlyDate() -> String?
    func loadAdjust(date: String) -> [StepAdjustment]
    func loadSlotsRange(minDate: String, maxDate: String) -> [SlotDayRecord]
    func clearDay(date: String)
    func clearAllHourly()
    func loadSlotsAll() -> [SlotEntry]
    func loadAdjustAll() -> [AdjustmentEntry]
    func replaceAllFromBackup(entries: [(String, Int)], slots: [(String, Int, Int)], adjustments: [(String, Int, Int)])
    func clearAllAndImport(entries: [(String, Int)])
    func clearAllAndInsert(entries: [(String, Int)], slots: [String: [Int]], adjustments: [(String, Int, Int)])
}

extension StepsDatabase: StepDatabaseProtocol {}
