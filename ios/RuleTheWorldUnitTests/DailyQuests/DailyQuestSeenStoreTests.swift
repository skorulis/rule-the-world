import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct DailyQuestSeenStoreTests {
    @Test func persistsDeduplicatedIdentitiesAcrossStoreInstances() async throws {
        let database = try AppDatabase.inMemory()
        let store = DailyQuestSeenStore(database: database)
        try await store.markSeen(day: "2026-11-30", ids: ["a", "b"])
        try await store.markSeen(day: "2026-11-30", ids: ["a", "c"])
        let restored = DailyQuestSeenStore(database: database)
        #expect(try await restored.seenIDs(day: "2026-11-30") == ["a", "b", "c"])
    }

    @Test func dayIsPartOfTheIdentityAndOlderDaysArePruned() async throws {
        let store = DailyQuestSeenStore(database: try AppDatabase.inMemory())
        try await store.markSeen(day: "2026-11-30", ids: ["common"])
        #expect(try await store.seenIDs(day: "2026-12-01").isEmpty)
        #expect(try await store.seenIDs(day: "2026-11-30").isEmpty)
        try await store.markSeen(day: "2026-12-01", ids: ["common"])
        #expect(try await store.seenIDs(day: "2026-12-01") == ["common"])
    }

    @Test func logoutErasesSeenStateAndRecreatesTheTable() async throws {
        let database = try AppDatabase.inMemory()
        let store = DailyQuestSeenStore(database: database)
        try await store.markSeen(day: "2026-11-30", ids: ["a"])
        database.session.invalidate()
        try database.erase()
        database.session.activate()
        #expect(try await store.seenIDs(day: "2026-11-30").isEmpty)
        try await store.markSeen(day: "2026-11-30", ids: ["b"])
        #expect(try await store.seenIDs(day: "2026-11-30") == ["b"])
    }

    @Test func invalidatedSessionCannotReadOrWriteSeenState() async throws {
        let database = try AppDatabase.inMemory()
        let store = DailyQuestSeenStore(database: database)
        database.session.invalidate()
        await #expect(throws: CancellationError.self) {
            try await store.markSeen(day: "2026-11-30", ids: ["a"])
        }
        await #expect(throws: CancellationError.self) {
            try await store.seenIDs(day: "2026-11-30")
        }
        database.session.activate()
        #expect(try await store.seenIDs(day: "2026-11-30").isEmpty)
    }
}
