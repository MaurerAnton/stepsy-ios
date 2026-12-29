// SPDX-License-Identifier: GPL-3.0-only
// DatabaseTests.swift - SQLite persistence, hourly slot dirty masks, day parts SQL, backup replace, and v1 migration tests.

import XCTest
import SQLite3
@testable import StepsyCore

final class DatabaseTests: XCTestCase {
    private var db: StepsDatabase!

    override func setUpWithError() throws {
        db = try StepsDatabase.makeInMemory(todayProvider: { "2026-06-15" })
    }

    override func tearDown() {
        db = nil
        super.tearDown()
    }

    func testAddAndQueryHistoryEntries() {
        db.addEntry(date: "2026-06-10", steps: 5000)
        db.addEntry(date: "2026-06-11", steps: 8000)
        db.addEntry(date: "2026-06-12", steps: 12000)

        XCTAssertEqual(db.firstEntry, "2026-06-10")
        XCTAssertEqual(db.lastEntry, "2026-06-12")
        XCTAssertEqual(db.getSumSteps("2026-06-10", "2026-06-12"), 25000)
        XCTAssertEqual(db.avgSteps(minDate: "2026-06-10", maxDate: "2026-06-12"), 8333)
        XCTAssertEqual(db.totalStepsExcluding("2026-06-12"), 13000)

        // Upsert updates existing row
        db.addEntry(date: "2026-06-11", steps: 9000)
        XCTAssertEqual(db.getSumSteps("2026-06-10", "2026-06-12"), 26000)

        let entries = db.getEntries(minDate: "2026-06-10", maxDate: "2026-06-12")
        XCTAssertEqual(entries.count, 3)
        XCTAssertEqual(entries[1].steps, 9000)
    }

    func testEmptyDatabaseBehavior() {
        XCTAssertNil(db.firstEntry)
        XCTAssertNil(db.lastEntry)
        XCTAssertEqual(db.getSumSteps("2000-01-01", "2099-12-31"), 0)
        XCTAssertEqual(db.avgSteps(minDate: "2000-01-01", maxDate: "2099-12-31"), 0)
        XCTAssertEqual(db.totalStepsExcluding("2026-06-15"), 0)
        XCTAssertTrue(db.getEntries(minDate: nil, maxDate: nil).isEmpty)
    }

    func testChangeStampTouchesForPastDatesButNotToday() {
        let initial = db.changeStamp
        db.addEntry(date: "2026-06-15", steps: 100)
        XCTAssertEqual(db.changeStamp, initial)
        db.addEntry(date: "2026-06-14", steps: 200)
        XCTAssertEqual(db.changeStamp, initial + 1)
        db.addEntry(date: "2026-06-13", steps: 300)
        XCTAssertEqual(db.changeStamp, initial + 2)
    }

    func testLoadDayStepsExclusiveUpperBound() {
        db.addEntry(date: "2026-06-10", steps: 1000)
        db.addEntry(date: "2026-06-11", steps: 2000)
        db.addEntry(date: "2026-06-12", steps: 3000)
        let rows = db.loadDaySteps(minDate: "2026-06-10", beforeDate: "2026-06-12")
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].0, "2026-06-10")
        XCTAssertEqual(rows[1].1, 2000)
    }

    func testSaveSlotsWithDirtyMaskAndLoad() {
        var slots = [Int](repeating: 0, count: StepsDatabase.slotCount)
        slots[8] = 1500
        slots[9] = 2200
        slots[14] = 900
        let mask: UInt64 = (1 << 8) | (1 << 9) | (1 << 14)
        db.saveSlots(date: "2026-06-15", slots: slots, dirtyMask: mask)

        let loaded = db.loadSlots(date: "2026-06-15")
        XCTAssertEqual(loaded[8], 1500)
        XCTAssertEqual(loaded[9], 2200)
        XCTAssertEqual(loaded[14], 900)
        XCTAssertEqual(loaded[10], 0)
        XCTAssertTrue(db.hasSlots(date: "2026-06-15"))
        XCTAssertFalse(db.hasSlots(date: "2026-06-14"))
        XCTAssertEqual(db.firstHourlyDate(), "2026-06-15")

        // Setting dirty slot to 0 deletes row
        slots[8] = 0
        db.saveSlots(date: "2026-06-15", slots: slots, dirtyMask: 1 << 8)
        XCTAssertEqual(db.loadSlots(date: "2026-06-15")[8], 0)
    }

    func testDayPartsGroupingAndAdjustments() {
        var slots = [Int](repeating: 0, count: StepsDatabase.slotCount)
        slots[0] = 100   // night (0..5)
        slots[6] = 500   // morning (6..11)
        slots[12] = 300  // afternoon (12..17)
        slots[18] = 200  // evening (18..23)
        db.saveSlots(date: "2026-06-15", slots: slots, dirtyMask: (1 << 0) | (1 << 6) | (1 << 12) | (1 << 18))
        db.addAdjust(date: "2026-06-15", minute: 540, delta: -50)
        db.saveSlots(date: "2026-06-14", slots: slots, dirtyMask: (1 << 0) | (1 << 6) | (1 << 12) | (1 << 18))

        let rows = db.loadDayParts(minDate: "2026-06-14", maxDate: "2026-06-15")
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0].parts, [100, 500, 300, 200, 1100])
        XCTAssertEqual(rows[1].parts, [100, 500, 300, 200, 1100])

        let adjust = db.loadAdjust(date: "2026-06-15")
        XCTAssertEqual(adjust.count, 1)
        XCTAssertEqual(adjust[0].minute, 540)
        XCTAssertEqual(adjust[0].delta, -50)
    }

    func testRangeQueriesClearAndBackupReplace() {
        var slots = [Int](repeating: 0, count: StepsDatabase.slotCount)
        slots[5] = 400
        db.clearAllAndInsert(
            entries: [("2026-06-10", 4000), ("2026-06-11", 9000)],
            slots: ["2026-06-10": slots],
            adjustments: [("2026-06-10", 600, -100)]
        )

        XCTAssertEqual(db.loadSlotsRange(minDate: "2026-06-10", maxDate: "2026-06-11").count, 1)
        XCTAssertEqual(db.loadSlotsAll().count, 1)
        XCTAssertEqual(db.loadAdjustAll().count, 1)

        db.replaceAllFromBackup(
            entries: [("2026-06-15", 11000)],
            slots: [("2026-06-15", 12, 600)],
            adjustments: [("2026-06-15", 1440, 200)]
        )
        XCTAssertEqual(db.getSumSteps("2000-01-01", "2099-12-31"), 11000)
        XCTAssertEqual(db.loadSlots(date: "2026-06-15")[12], 600)
        XCTAssertEqual(db.loadAdjust(date: "2026-06-15")[0].delta, 200)

        db.clearDay(date: "2026-06-15")
        XCTAssertFalse(db.hasSlots(date: "2026-06-15"))
        XCTAssertTrue(db.loadAdjust(date: "2026-06-15").isEmpty)

        db.clearAllHourly()
        XCTAssertNil(db.firstHourlyDate())
    }

    func testMigrationFromV1TimestampSchema() throws {
        let tmpPath = NSTemporaryDirectory() + "stepsy_v1_mig_\(UUID().uuidString).sqlite"
        defer { try? FileManager.default.removeItem(atPath: tmpPath) }
        var raw: OpaquePointer?
        XCTAssertEqual(sqlite3_open(tmpPath, &raw), SQLITE_OK)
        let createSql = "CREATE TABLE History (timestamp INTEGER PRIMARY KEY, stepsy INT NOT NULL);"
        XCTAssertEqual(sqlite3_exec(raw, createSql, nil, nil, nil), SQLITE_OK)
        // Insert two timestamps on the same day (morning and afternoon) + one invalid row
        // 2026-01-01T08:00:00Z = 1767254400000; 2026-01-01T14:00:00Z = 1767276000000 (both snap to 2026-01-01)
        let insertSql = """
            INSERT INTO History (timestamp, stepsy) VALUES
            (1767254400000, 1500),
            (1767276000000, 2500),
            (0, 999);
            """
        XCTAssertEqual(sqlite3_exec(raw, insertSql, nil, nil, nil), SQLITE_OK)
        sqlite3_close(raw)

        let migDb = try StepsDatabase(path: tmpPath)
        try migDb.migrateFromV1TimestampTable()
        XCTAssertEqual(migDb.getSumSteps("2026-01-01", "2026-01-01"), 4000)
        // Second migration should be idempotent
        try migDb.migrateFromV1TimestampTable()
        XCTAssertEqual(migDb.getSumSteps("2026-01-01", "2026-01-01"), 4000)
    }
}
