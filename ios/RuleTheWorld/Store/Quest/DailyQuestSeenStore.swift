import Foundation
import GRDB

@MainActor
final class DailyQuestSeenStore {
    private let database: AppDatabase

    init(database: AppDatabase) {
        self.database = database
    }

    func seenIDs(day: String) async throws -> Set<String> {
        try await database.write { db in
            try db.execute(sql: "DELETE FROM dailyQuestSeen WHERE day < ?", arguments: [day])
            return Set(try String.fetchAll(
                db, sql: "SELECT questID FROM dailyQuestSeen WHERE day = ?", arguments: [day]
            ))
        }
    }

    func markSeen(day: String, ids: Set<String>) async throws {
        try await database.write { db in
            for id in ids {
                try db.execute(sql: "INSERT OR IGNORE INTO dailyQuestSeen (day, questID) VALUES (?, ?)",
                               arguments: [day, id])
            }
            try db.execute(sql: "DELETE FROM dailyQuestSeen WHERE day < ?", arguments: [day])
        }
    }
}
