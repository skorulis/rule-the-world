import Foundation
import GRDB

@MainActor
final class HexVisitLogStore {
    private let database: AppDatabase
    var session: AccountSession { database.session }

    init(database: AppDatabase) {
        self.database = database
    }

    nonisolated struct RecordResult: Sendable {
        let entry: HexVisitLog
        let isNewDailyVisit: Bool
    }

    func record(_ entry: HexVisitLog) async throws -> HexVisitLog {
        try await recordWithResult(entry).entry
    }

    func recordWithResult(_ entry: HexVisitLog) async throws -> RecordResult {
        try await database.write { db in
            let last = try HexVisitLog
                .filter(Column("hexId") == entry.cell)
                .order(Column("id").desc)
                .fetchOne(db)
            if let last,
               HexVisit.scoringCalendar.isDate(last.timestamp, inSameDayAs: entry.timestamp) {
                var merged = last.merging(entry)
                try merged.update(db)
                return RecordResult(entry: merged, isNewDailyVisit: false)
            }
            var new = entry
            new.id = nil
            new.uploadID = UUID().uuidString
            new.uploaded = false
            try new.insert(db)
            return RecordResult(entry: new, isNewDailyVisit: true)
        }
    }

    func visitCount(for cell: HexCell) async throws -> Int {
        try await database.read { db in
            try Int.fetchOne(
                db,
                sql: "SELECT COALESCE(SUM(count), 0) FROM hexVisitLog WHERE hexId = ?",
                arguments: [cell]
            ) ?? 0
        }
    }

    func pending(after id: Int64 = 0, through lastID: Int64 = .max, limit: Int = 500) async throws -> [HexVisitLog] {
        try await database.read { db in
            try HexVisitLog.filter(Column("uploaded") == false)
                .filter(Column("id") > id && Column("id") <= lastID)
                .order(Column("id").asc).limit(limit).fetchAll(db)
        }
    }

    func markUploaded(_ entries: [HexVisitLog], acceptedIDs: Set<String>) async throws {
        try await database.write { db in
            for entry in entries where acceptedIDs.contains(entry.uploadID) {
                _ = try HexVisitLog.filter(Column("uploadID") == entry.uploadID && Column("count") == entry.count)
                    .updateAll(db, Column("uploaded").set(to: true))
            }
        }
    }

    func deleteUploaded() async throws {
        try await database.write { db in
            try HexVisitLog.filter(Column("uploaded") == true).deleteAll(db)
        }
    }

    func latest() async throws -> HexVisitLog? {
        try await database.read { db in
            try HexVisitLog.order(Column("id").desc).fetchOne(db)
        }
    }

    func observeEntries(onChange: ([HexVisitLog]) -> Void) async throws {
        let observation = ValueObservation.tracking { db in
            try HexVisitLog.order(Column("id").desc).fetchAll(db)
        }
        let id = session.id
        for try await entries in observation.values(in: database.writer) {
            guard session.isCurrent(id) else { return }
            onChange(entries)
        }
    }

    func all() async throws -> [HexVisitLog] {
        try await database.read { db in
            try HexVisitLog.order(Column("id").asc).fetchAll(db)
        }
    }
}
