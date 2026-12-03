import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct HexInfoStoreTests {
    private func makeStore() throws -> HexInfoStore {
        try HexInfoStore(database: AppDatabase.inMemory())
    }

    @MainActor
    @Test func firstVisitScoresOne() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let visit = try await store.recordVisit(cell, at: date)
        #expect(visit.score == 1)
        #expect(visit.total == 1)
        #expect(visit.lastScore == 1)
        #expect(visit.lastVisit == date)
    }

    @MainActor
    @Test func secondVisitSameDayDoesNotExceedDailyCap() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        _ = try await store.recordVisit(cell, at: Date(timeIntervalSince1970: 1_700_000_000))
        let date = Date(timeIntervalSince1970: 1_700_000_100)
        let visit = try await store.recordVisit(cell, at: date)
        #expect(visit.total == 1)
        #expect(visit.score == 1)
        #expect(visit.lastScore == 1)
        #expect(visit.lastVisit == date)
    }

    @MainActor
    @Test func returningToCellSameDayDoesNotAddVisitOrScore() async throws {
        let store = try makeStore()
        let cellA = HexCell(rawValue: 0x8A283082876FFFF)
        let cellB = HexCell(rawValue: 0x8A283082872FFFF)
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        _ = try await store.recordVisit(cellA, score: 0.5, at: start)
        _ = try await store.recordVisit(cellB, at: start.addingTimeInterval(60))
        let visit = try await store.recordVisit(cellA, score: 1, at: start.addingTimeInterval(120))
        #expect(visit.total == 1)
        #expect(visit.score == 1)
        #expect(visit.lastScore == 1)
        let sameScore = try await store.recordVisit(cellA, score: 0.25, at: start.addingTimeInterval(180))
        #expect(sameScore.total == 1)
        #expect(sameScore.score == 1)
    }

    @MainActor
    @Test func visitOnLaterDayScoresAgain() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        _ = try await store.recordVisit(cell, at: Date(timeIntervalSince1970: 1_700_000_000))
        let visit = try await store.recordVisit(cell, at: Date(timeIntervalSince1970: 1_700_000_000 + 86_400 * 2))
        #expect(visit.score == 2)
        #expect(visit.lastScore == 1)
    }

    @Test func restoreIsIdempotentAndPreservesNewerLocalVisits() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        let localDate = Date(timeIntervalSince1970: 1_800_000_000)
        let localOnly = HexCell(rawValue: 0x8A2830828007FFF)
        _ = try await store.recordVisit(cell, at: localDate)
        _ = try await store.recordVisit(localOnly, at: localDate)
        let remote = HexInfo(
            cell: cell, totals: HexTotals(totalVisits: 50, rivalScore: 3),
            userVisit: HexVisit(
                lastVisit: localDate.addingTimeInterval(-86_400), score: 10, lastScore: 0.5, total: 42
            )
        )

        try await store.restore([remote])
        try await store.restore([remote])

        let restored = try #require(try await store.info(for: cell))
        let restoredVisit = try #require(restored.userVisit)
        #expect(restoredVisit.score == 10)
        #expect(restoredVisit.total == 42)
        #expect(restoredVisit.lastVisit == localDate)
        #expect(restoredVisit.lastScore == 1)
        #expect(restored.totals?.totalVisits == 50)
        #expect(restored.totals?.rivalScore == 3)
        #expect(try await store.info(for: localOnly) != nil)
    }

    @Test func battlePenaltyAppliesOnceAndPreservesUnsyncedWalkingProgress() async throws {
        let database = try AppDatabase.inMemory()
        let store = HexInfoStore(database: database)
        let cell = HexCell(rawValue: 0x8a2830828767fff)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let original = HexInfo(cell: cell, totals: nil,
                               userVisit: HexVisit(lastVisit: date, score: 10, lastScore: 0, total: 10))
        try await store.restore([original])
        _ = try await store.recordVisit(cell, score: 0.5, at: date)
        let defeated = HexInfo(cell: cell, totals: nil, userVisit: HexVisit(
            lastVisit: date, score: 1, lastScore: 0, total: 10, battlePenalty: 9
        ))
        try await store.restore([defeated])
        try await store.restore([defeated])
        #expect(try await store.visit(for: cell)?.score == 1.5)
        #expect(try await store.visit(for: cell)?.battlePenalty == 9)
        try await store.restore([original])
        #expect(try await store.visit(for: cell)?.score == 1.5)
        let afterWalking = try await store.recordVisit(cell, score: 1, at: date)
        #expect(afterWalking.score == 2)
        #expect(afterWalking.battlePenalty == 9)
        let reloaded = HexInfoStore(database: database)
        await reloaded.reload()
        #expect(try await reloaded.visit(for: cell)?.score == 2)
        #expect(try await reloaded.visit(for: cell)?.battlePenalty == 9)
    }

    @Test func optimisticRollbackDoesNotUndoAnIncomingBattlePenalty() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8a2830828767fff)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        try await store.restore([HexInfo(cell: cell, totals: nil,
                                        userVisit: HexVisit(lastVisit: date, score: 10, lastScore: 0))])
        let previous = try await store.applyManeuver(bonus: 1, to: [cell])
        try await store.restore([HexInfo(cell: cell, totals: nil, userVisit: HexVisit(
            lastVisit: date, score: 1, lastScore: 0, battlePenalty: 9
        ))])
        try await store.undoManeuver(previous: previous, for: [cell])
        #expect(try await store.visit(for: cell)?.score == 1)
        #expect(try await store.visit(for: cell)?.battlePenalty == 9)
    }

    @Test func rollbackKeepsPenaltyRecordsCreatedAfterAnOptimisticInsert() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8a2830828767fff)
        let previous = try await store.applyManeuver(bonus: 1, to: [cell])
        try await store.restore([HexInfo(cell: cell, totals: nil, userVisit: HexVisit(
            lastVisit: .distantPast, score: 0, lastScore: 0, battlePenalty: 1
        ))])
        try await store.undoManeuver(previous: previous, for: [cell])
        #expect(try await store.visit(for: cell)?.score == 0)
        #expect(try await store.visit(for: cell)?.battlePenalty == 1)
    }

    @Test func repeatedBattlePenaltiesAndLegacySnapshotsCannotRestoreLostScore() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8a2830828767fff)
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        func info(score: Double, penalty: Double) -> HexInfo {
            HexInfo(cell: cell, totals: nil, userVisit: HexVisit(
                lastVisit: date, score: score, lastScore: 0, battlePenalty: penalty
            ))
        }
        try await store.restore([info(score: 10, penalty: 0)])
        try await store.restore([info(score: 1, penalty: 9)])
        try await store.restore([info(score: 6, penalty: 9)])
        try await store.restore([info(score: 0, penalty: 15)])
        try await store.restore([info(score: 1, penalty: 9)])
        try await store.restore([info(score: 10, penalty: 0)])
        #expect(try await store.visit(for: cell)?.score == 0)
        #expect(try await store.visit(for: cell)?.battlePenalty == 15)
    }

    @Test func staleCellsUsesOneHourCutoffAndKeepsFetchedEmptyTilesFresh() async throws {
        let store = try makeStore()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cells = (1...4).map { HexCell(rawValue: UInt64($0)) }
        let ages: [TimeInterval] = [3601, 3600, 3599, 0]
        try await store.restore(zip(cells, ages).map { cell, age in
            HexInfo(cell: cell, totals: nil, userVisit: nil, lastUpdate: now.addingTimeInterval(-age))
        })

        #expect(HexInfoRefreshPolicy.staleInterval == 3600)
        #expect(try await store.staleCells(in: cells, asOf: now) == [cells[0]])
    }

    @Test func staleCellsOrdersMissingThenOldestWithStableTies() async throws {
        let store = try makeStore()
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let cells = (1...7).map { HexCell(rawValue: UInt64($0)) }
        try await store.restore([
            HexInfo(cell: cells[0], totals: nil, userVisit: nil, lastUpdate: now.addingTimeInterval(-7200)),
            HexInfo(cell: cells[2], totals: nil, userVisit: nil),
            HexInfo(cell: cells[3], totals: nil, userVisit: nil, lastUpdate: now.addingTimeInterval(-10800)),
            HexInfo(cell: cells[4], totals: nil, userVisit: nil, lastUpdate: now.addingTimeInterval(-7200)),
            HexInfo(cell: cells[5], totals: nil, userVisit: nil, lastUpdate: now),
        ])

        let stale = try await store.staleCells(in: cells, asOf: now)
        #expect(stale == [cells[1], cells[2], cells[6], cells[3], cells[0], cells[4]])
    }

    @Test func saveKeepsLocalVisitWhenRemoteHasNone() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        let visit = try await store.recordVisit(cell, at: Date(timeIntervalSince1970: 1_700_000_000))

        let saved = try await store.save(
            HexInfo(cell: cell, totals: HexTotals(totalVisits: 7, rivalScore: 9), userVisit: nil)
        )

        #expect(saved.userVisit == visit)
        #expect(saved.totals?.totalVisits == 7)
        #expect(saved.totals?.rivalScore == 9)
        #expect(try await store.info(for: cell)?.totals?.rivalScore == 9)
    }

    @MainActor
    @Test func infoForUnknownCellIsNil() async throws {
        let store = try makeStore()
        let info = try await store.info(for: HexCell(rawValue: 0x8A283082876FFFF))
        #expect(info == nil)
    }

    @MainActor
    @Test func snapshotMarksVisitedCellAsMine() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        _ = try await store.recordVisit(cell)
        #expect(store.snapshot.states[cell] == .visited)
    }

    @MainActor
    @Test func snapshotMarksCellWithoutTotalsAsPartialVisit() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        _ = try await store.recordVisit(cell, score: 0.5)
        #expect(store.snapshot.states[cell] == .partialVisit)
    }

    @MainActor
    @Test func snapshotMarksCellAsOwnedOnlyWhenTotalsAreAvailable() async throws {
        let store = try makeStore()
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        _ = try await store.recordVisit(cell)
        #expect(store.snapshot.states[cell] == .visited)

        _ = try await store.save(
            HexInfo(cell: cell, totals: HexTotals(totalVisits: 7, rivalScore: 0), userVisit: nil)
        )
        #expect(store.snapshot.states[cell] == .owned)

        _ = try await store.save(
            HexInfo(cell: cell, totals: HexTotals(totalVisits: 7, rivalScore: 99), userVisit: nil)
        )
        #expect(store.snapshot.states[cell] == .rivalOwned)
    }
}
