// SPDX-License-Identifier: GPL-3.0-only
// BackupTests.swift - Full JSON, CSV, Path, and Paseo SQLite import/export plus scheduler retention tests.

import XCTest
import SQLite3
@testable import StepsyCore

final class BackupTests: XCTestCase {
    private var prefs: AppPreferences!
    private var db: StepsDatabase!
    private var importer: BackupImport!

    override func setUpWithError() throws {
        prefs = AppPreferences(suiteName: "com.maureranton.stepsy.tests.backup.\(UUID().uuidString)")
        prefs.clearAllForTests()
        db = try StepsDatabase.makeInMemory()
        importer = BackupImport(database: db, preferences: prefs)
    }

    override func tearDown() {
        prefs.clearAllForTests()
        prefs = nil
        db = nil
        importer = nil
        super.tearDown()
    }

    func testFullBackupRoundTrip() {
        db.addEntry(date: "2026-06-10", steps: 5000)
        db.addEntry(date: "2026-06-15", steps: 8000)
        var slots = [Int](repeating: 0, count: 24)
        slots[9] = 3000
        db.saveSlots(date: "2026-06-10", slots: slots, dirtyMask: 1 << 9)
        db.addAdjust(date: "2026-06-10", minute: 600, delta: 250)
        prefs.dailyGoalTarget = 12345
        prefs.theme = "dark"
        prefs.unitSystem = .imperial
        prefs.hourlyBreakdown = true
        prefs.steps = 8000
        prefs.date = "2026-06-15"

        let exported = BackupExport.writeFull(database: db, preferences: prefs)
        XCTAssertEqual(importer.detectFormat(data: exported), .full)

        // Clear into fresh state
        db.clearAllAndInsert(entries: [], slots: [:], adjustments: [])
        prefs.dailyGoalTarget = 5000
        prefs.theme = "light"
        prefs.unitSystem = .metric

        let outcome = importer.importAndReplace(data: exported)
        if case .imported(let rows, let failed, _) = outcome {
            XCTAssertEqual(rows, 2)
            XCTAssertEqual(failed, 0)
        } else {
            XCTFail("Expected imported outcome, got \(outcome)")
        }
        XCTAssertEqual(db.getSumSteps("2026-06-10", "2026-06-10"), 5000)
        XCTAssertEqual(db.loadSlots(date: "2026-06-10")[9], 3000)
        XCTAssertEqual(db.loadAdjust(date: "2026-06-10").first?.delta, 250)
        XCTAssertEqual(prefs.dailyGoalTarget, 12345)
        XCTAssertEqual(prefs.theme, "dark")
        XCTAssertEqual(prefs.unitSystem, .imperial)
    }

    func testUnsupportedAndInvalidFormats() {
        XCTAssertEqual(importer.detectFormat(data: Data()), .invalid)
        XCTAssertEqual(importer.detectFormat(data: Data("hello world".utf8)), .invalid)
        let future = Data(#"{"format":"stepsy-backup","version":99,"history":[]}"#.utf8)
        XCTAssertEqual(importer.detectFormat(data: future), .unsupported)
        XCTAssertEqual(importer.importAndReplace(data: future), .unsupported)
    }

    func testCsvExportAndImportWithTimestampSnapping() {
        db.addEntry(date: "2026-06-10", steps: 4000)
        db.addEntry(date: "2026-06-11", steps: 7000)
        let csv = BackupExport.writeCsv(database: db)
        XCTAssertTrue(csv.contains("2026-06-10,4000\r\n"))

        // Append a legacy timestamp row (2026-01-01T14:00Z => snaps to 2026-01-02)
        let modified = csv + "1767276000000,3333\r\n"
        let data = Data(modified.utf8)
        XCTAssertEqual(importer.detectFormat(data: data), .csv)

        let outcome = importer.importAndReplace(data: data)
        if case .imported(let rows, _, _) = outcome {
            XCTAssertEqual(rows, 3)
        } else {
            XCTFail("Expected CSV import")
        }
        XCTAssertEqual(db.getSumSteps("2026-01-02", "2026-01-02"), 3333)
    }

    func testPathImportAppliesThemeAndGoal() {
        let json = """
        {
          "step_history_list": ["2026-05-01:6000", "2026-05-02:9000", null, "bad"],
          "daily_goal": 8500,
          "theme_mode": "dark"
        }
        """
        let data = Data(json.utf8)
        XCTAssertEqual(importer.detectFormat(data: data), .path)
        let outcome = importer.importAndReplace(data: data)
        if case .imported(let rows, let failed, _) = outcome {
            XCTAssertEqual(rows, 2)
            XCTAssertEqual(failed, 2)
        } else {
            XCTFail("Expected Path import")
        }
        XCTAssertEqual(prefs.dailyGoalTarget, 8500)
        XCTAssertEqual(prefs.theme, "dark")
        XCTAssertEqual(db.getSumSteps("2026-05-01", "2026-05-02"), 15000)
    }

    func testPaseoSQLiteImport() throws {
        let tmp = NSTemporaryDirectory() + "paseo_test_\(UUID().uuidString).db"
        defer { try? FileManager.default.removeItem(atPath: tmp) }
        var raw: OpaquePointer?
        XCTAssertEqual(sqlite3_open(tmp, &raw), SQLITE_OK)
        let create = """
            CREATE TABLE hours (
                date TEXT, hour INTEGER, startSteps INTEGER, endSteps INTEGER, edit INTEGER
            );
            INSERT INTO hours VALUES ('20260501', 8, 1000, 1600, 0);
            INSERT INTO hours VALUES ('20260501', 9, 2000, 2900, 0);
            INSERT INTO hours VALUES ('20260501', NULL, 10, 510, 0);
            INSERT INTO hours VALUES ('20260502', 17, NULL, 4000, 1);
            """
        XCTAssertEqual(sqlite3_exec(raw, create, nil, nil, nil), SQLITE_OK)
        sqlite3_close(raw)

        let data = try Data(contentsOf: URL(fileURLWithPath: tmp))
        XCTAssertEqual(importer.detectFormat(data: data), .paseo)
        let outcome = importer.importAndReplace(data: data)
        if case .imported(let rows, let failed, _) = outcome {
            XCTAssertEqual(rows, 2)
            XCTAssertEqual(failed, 0)
        } else {
            XCTFail("Expected Paseo import")
        }
        // 2026-05-01: 600 + 900 + 500 = 2000; 2026-05-02: 4000
        XCTAssertEqual(db.getSumSteps("2026-05-01", "2026-05-01"), 2000)
        XCTAssertEqual(db.loadSlots(date: "2026-05-01")[8], 600)
        XCTAssertEqual(db.loadSlots(date: "2026-05-01")[9], 900)
        XCTAssertEqual(db.getSumSteps("2026-05-02", "2026-05-02"), 4000)
    }

    func testBackupSchedulerDelayAndRetentionPruning() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("stepsy_bk_\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        prefs.backupFrequency = 1
        prefs.backupRetention = 2
        db.addEntry(date: "2026-06-10", steps: 5000)
        let scheduler = BackupScheduler(preferences: prefs, database: db)

        let baseDate = Date(timeIntervalSince1970: 1_781_500_400)
        for i in 0..<4 {
            let d = baseDate.addingTimeInterval(Double(i * 3600))
            let res = scheduler.performBackup(to: dir, now: d)
            if case .failed(let reason) = res {
                XCTFail("Backup failed: \(reason)")
            }
        }
        let filesBefore = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("stepsy_") }
        XCTAssertEqual(filesBefore.count, 4)

        let deleted = scheduler.pruneOldBackups(in: dir)
        XCTAssertEqual(deleted.count, 2)
        let filesAfter = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("stepsy_") }
        XCTAssertEqual(filesAfter.count, 2)
    }

    func testCalculateNextBackupDelay() {
        // 2026-06-15 10:00 UTC, dayStart 0, interval 1 => next backup at 2026-06-16 00:00 UTC = 14 hours = 50,400,000 ms
        let utc = TimeZone(secondsFromGMT: 0)!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let now = cal.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 10, minute: 0))!
        let delay = BackupScheduler.calculateNextBackupDelayMs(
            intervalDays: 1,
            dayStartHour: 0,
            nowMs: Int64(now.timeIntervalSince1970 * 1000.0),
            timeZone: utc
        )
        XCTAssertEqual(delay, 14 * 3600 * 1000)
    }
}
