import Foundation
import GRDB

/// Disposable SQL storage exclusively for the current account. Logout erases every table.
/// Global preferences, static resources, credentials and reset markers must live elsewhere.
nonisolated final class AppDatabase: Sendable {
    let session = AccountSession()
    let writer: any DatabaseWriter

    @MainActor
    func read<T: Sendable>(_ operation: @escaping @Sendable (Database) throws -> T) async throws -> T {
        let id = session.id
        let result = try await writer.read { db in
            try self.session.withCurrent(id) { try operation(db) }
        }
        guard session.isCurrent(id) else { throw CancellationError() }
        return result
    }

    @MainActor
    func write<T: Sendable>(_ operation: @escaping @Sendable (Database) throws -> T) async throws -> T {
        let id = session.id
        let result = try await writer.write { db in
            try self.session.withCurrent(id) { try operation(db) }
        }
        guard session.isCurrent(id) else { throw CancellationError() }
        return result
    }

    init(writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.makeMigrator().migrate(writer)
    }

    func erase() throws {
        try writer.erase()
        try Self.makeMigrator().migrate(writer)
    }

    private static func makeMigrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1 createHexVisit") { db in
            try db.create(table: "hexVisit") { table in
                table.column("hexId", .integer).primaryKey()
                table.column("lastVisit", .datetime).notNull()
                table.column("score", .double).notNull()
                table.column("lastScore", .double).notNull()
            }
        }
        migrator.registerMigration("v2 createHexVisitLog") { db in
            try db.create(table: "hexVisitLog") { table in
                table.autoIncrementedPrimaryKey("id")
                table.column("timestamp", .datetime).notNull()
                table.column("hexId", .integer).notNull().indexed()
                table.column("latitude", .double).notNull()
                table.column("longitude", .double).notNull()
                table.column("speed", .double)
                table.column("score", .double).notNull()
            }
        }
        migrator.registerMigration("v3 hexVisitLogLocationTypeAndCount") { db in
            try db.alter(table: "hexVisitLog") { table in
                table.add(column: "locationType", .text)
                    .notNull()
                    .defaults(to: LocationType.foreground.rawValue)
                table.add(column: "count", .integer)
                    .notNull()
                    .defaults(to: 1)
            }
        }
        migrator.registerMigration("v4 hexVisitLogUploadState") { db in
            try db.alter(table: "hexVisitLog") { table in
                table.add(column: "uploadID", .text).notNull().defaults(to: "")
                table.add(column: "uploaded", .boolean).notNull().defaults(to: false)
            }
            try db.execute(sql: "UPDATE hexVisitLog SET uploadID = lower(hex(randomblob(16)))")
            try db.create(index: "hexVisitLog_uploadID", on: "hexVisitLog", columns: ["uploadID"], unique: true)
            try db.create(index: "hexVisitLog_pending", on: "hexVisitLog", columns: ["uploaded", "id"])
        }
        migrator.registerMigration("v5 hexVisitTotal") { db in
            try db.alter(table: "hexVisit") { table in
                table.add(column: "total", .integer).notNull().defaults(to: 0)
            }
            try db.execute(sql: """
                UPDATE hexVisit SET total = (
                    SELECT COALESCE(SUM(count), 0) FROM hexVisitLog WHERE hexVisitLog.hexId = hexVisit.hexId
                )
                """)
        }
        migrator.registerMigration("v6 hexInfoJson") { db in
            try db.drop(table: "hexVisit")
            try db.create(table: "hexInfo") { table in
                table.column("hexId", .integer).primaryKey()
                table.column("json", .blob).notNull()
            }
        }
        migrator.registerMigration("v7 dailyQuestSeen") { db in
            try db.create(table: "dailyQuestSeen") { table in
                table.column("day", .text).notNull()
                table.column("questID", .text).notNull()
                table.primaryKey(["day", "questID"])
            }
        }
        return migrator
    }

    static func onDisk() throws -> AppDatabase {
        let directory = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("RuleTheWorld", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let pool = try DatabasePool(path: directory.appendingPathComponent("db.sqlite").path)
        return try AppDatabase(writer: pool)
    }

    static func inMemory() throws -> AppDatabase {
        try AppDatabase(writer: DatabaseQueue())
    }
}
