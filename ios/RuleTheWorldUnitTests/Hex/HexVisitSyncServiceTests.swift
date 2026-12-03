import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

nonisolated struct UploadedVisit: Decodable {
    let id: String
    var uploadID: String { id }
}

nonisolated struct UploadedVisitBatch: Decodable {
    let visits: [UploadedVisit]
}

@MainActor
final class VisitUploadSession {
    var calls: [[UploadedVisit]] = []
    var hexInfos: [HexInfo] = []
    var rankings: [ProfileSummary.Ranking] = []
    var profileData = Data(#"{"rankings":[]}"#.utf8)
    var profileRequests = 0
    var handler: (([UploadedVisit]) async throws -> Set<String>)?

    lazy var service: AuthenticatedService = {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("token")
        return AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { [weak self] request in
            guard let self else { throw CancellationError() }
            return try await self.respond(to: request)
        })
    }()

    private func respond(to request: URLRequest) async throws -> (Data, URLResponse) {
        if request.url?.path == "/api/me" {
            profileRequests += 1
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (profileData, response)
        }
        let entries = try JSONDecoder().decode(UploadedVisitBatch.self, from: request.httpBody ?? Data()).visits
        calls.append(entries)
        let accepted: Set<String>
        if let handler {
            accepted = try await handler(entries)
        } else {
            accepted = Set(entries.map(\.uploadID))
        }
        struct Response: Encodable {
            let acceptedIds: [String]
            let hexInfos: [HexInfo]
            let rankings: [ProfileSummary.Ranking]
        }
        let data = try JSONEncoder().encode(Response(
            acceptedIds: Array(accepted), hexInfos: hexInfos, rankings: rankings))
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (data, response)
    }
}

@MainActor
struct HexVisitSyncServiceTests {
    func entry(
        cell: UInt64 = 0x8A283082876FFFF,
        score: Double = 0.5,
        timestamp: Date = Date(timeIntervalSince1970: 1_700_000_000)
    ) -> HexVisitLog {
        HexVisitLog(
            timestamp: timestamp, cell: HexCell(rawValue: cell),
            latitude: -33.89, longitude: 151.19, speed: 2, score: score
        )
    }

    func tokenStore() -> AuthTokenStore {
        let store = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        store.save("token")
        return store
    }

    @Test func previousSessionUploadCannotRestoreDataAfterResetEvenWithSameToken() async throws {
        let database = try AppDatabase.inMemory()
        let store = HexVisitLogStore(database: database)
        let infos = HexInfoStore(database: database)
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        uploader.hexInfos = [
            HexInfo(
                cell: entry().cell, totals: nil,
                userVisit: HexVisit(lastVisit: .now, score: 99, lastScore: 1)
            ),
        ]
        let gate = AccountRequestGate()
        uploader.handler = { entries in
            await gate.suspend()
            return Set(entries.map(\.uploadID))
        }
        let sync = HexVisitSyncService(
            store: store, hexInfoStore: infos, uploader: uploader.service, tokenStore: tokenStore()
        )
        let upload = Task { try await sync.syncPendingVisits() }
        await gate.waitUntilStarted()
        database.session.invalidate()
        sync.stop()
        try database.erase()
        infos.clearCache()
        database.session.activate()
        await gate.release()
        try await upload.value
        #expect(try await infos.visit(for: entry().cell) == nil)
        #expect(try await store.all().isEmpty)
        #expect(!sync.isSyncing)
    }

    @Test func emptyOrSignedOutQueuesDoNotMakeNetworkCalls() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        let uploader = VisitUploadSession()
        let tokens = tokenStore()
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokens)
        try await sync.syncPendingVisits()
        _ = try await store.record(entry())
        tokens.clear()
        try await sync.syncPendingVisits()
        #expect(uploader.calls.isEmpty)
    }

    @Test func syncUpdatesStoredProfileRankings() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        uploader.rankings = [ProfileSummary.Ranking(id: 7, type: "suburb", number: 1, visited: 5, owned: 3)]
        let profileStore = ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore())
        profileStore.save(try JSONDecoder().decode(
            ProfileSummary.self,
            from: Data(#"{"visited":25,"rankings":[{"id":1,"type":"country","number":2}]}"#.utf8)))
        let sync = HexVisitSyncService(
            store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()),
            uploader: uploader.service, tokenStore: tokenStore(), profileStore: profileStore)
        try await sync.syncPendingVisits()
        let summary = try #require(profileStore.summary)
        #expect(summary.visited == 25)
        #expect(summary.rankings.count == 1)
        #expect(summary.rankings[0].id == 7)
        #expect(summary.rankings[0].type == "suburb")
    }

    @Test func successfulUploadsAreNotSentAgain() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokenStore())
        try await sync.syncPendingVisits()
        try await sync.syncPendingVisits()
        #expect(uploader.calls.count == 1)
        #expect(try await store.pending().isEmpty)
    }

    @Test(arguments: [0.0, 1.0, 2.0])
    func syncRefreshesOwnershipFromRivalScores(rivalScore: Double) async throws {
        let database = try AppDatabase.inMemory()
        let store = HexVisitLogStore(database: database)
        let infos = HexInfoStore(database: database)
        let visit = entry(score: 1)
        _ = try await store.record(visit)
        _ = try await infos.recordVisit(visit.cell, at: visit.timestamp)
        let uploader = VisitUploadSession()
        let remote = HexInfo(
            cell: visit.cell, totals: HexTotals(totalVisits: 8, rivalScore: rivalScore),
            userVisit: HexVisit(lastVisit: visit.timestamp, score: 1, lastScore: 1, total: 1)
        )
        uploader.hexInfos = [remote]
        let sync = HexVisitSyncService(store: store, hexInfoStore: infos, uploader: uploader.service, tokenStore: tokenStore())
        try await sync.syncPendingVisits()
        #expect(try await infos.info(for: visit.cell) == remote)
        let expected: HexState = rivalScore == 0 ? .owned : rivalScore == 1 ? .contested : .rivalOwned
        #expect(infos.snapshot.states[visit.cell] == expected)
        #expect(try await store.pending().isEmpty)
    }

    @Test func syncPreservesVisitsRecordedDuringUpload() async throws {
        let database = try AppDatabase.inMemory()
        let store = HexVisitLogStore(database: database)
        let infos = HexInfoStore(database: database)
        let visit = entry(score: 0.5)
        _ = try await store.record(visit)
        _ = try await infos.recordVisit(visit.cell, score: 0.5, at: visit.timestamp)
        let uploader = VisitUploadSession()
        uploader.hexInfos = [HexInfo(
            cell: visit.cell, totals: HexTotals(totalVisits: 8, rivalScore: 1),
            userVisit: HexVisit(lastVisit: visit.timestamp, score: 0.5, lastScore: 0.5, total: 1)
        ), ]
        uploader.handler = { entries in
            _ = try await infos.recordVisit(visit.cell, score: 1, at: visit.timestamp)
            _ = try await store.record(entry(score: 1))
            return Set(entries.map(\.uploadID))
        }
        let sync = HexVisitSyncService(store: store, hexInfoStore: infos, uploader: uploader.service, tokenStore: tokenStore())
        try await sync.syncPendingVisits()
        let updated = try #require(try await infos.info(for: visit.cell))
        #expect(updated.userVisit?.score == 1)
        #expect(updated.userVisit?.total == 1)
        #expect(updated.totals?.rivalScore == 1)
        #expect(infos.snapshot.states[visit.cell] == .contested)
        #expect(try await store.pending().count == 1)
    }

    @Test func failureLeavesVisitsPendingForRetry() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        uploader.handler = { _ in throw URLError(.notConnectedToInternet) }
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokenStore())
        await #expect(throws: URLError.self) { try await sync.syncPendingVisits() }
        #expect(try await store.pending().count == 1)
        uploader.handler = nil
        try await sync.syncPendingVisits()
        #expect(uploader.calls.count == 2)
        #expect(try await store.pending().isEmpty)
    }

    @Test func chunksOutstandingVisitsAtServerLimit() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        for index in 0..<501 {
            _ = try await store.record(entry(
                cell: index.isMultiple(of: 2) ? 0x8A283082876FFFF : 0x8A283082872FFFF,
                timestamp: Date(timeIntervalSince1970: 1_700_000_000 + Double(index) * 86_400)
            ))
        }
        let uploader = VisitUploadSession()
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokenStore())
        try await sync.syncPendingVisits()
        #expect(uploader.calls.map(\.count) == [500, 1])
        #expect(try await store.pending().isEmpty)
    }

    @Test func partialAcknowledgementsLeaveOtherVisitsPending() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        let first = try await store.record(entry())
        let second = try await store.record(entry(cell: 0x8A283082872FFFF))
        let uploader = VisitUploadSession()
        uploader.handler = { _ in [first.uploadID] }
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokenStore())
        try await sync.syncPendingVisits()
        #expect(try await store.pending().map(\.uploadID) == [second.uploadID])
    }

    @Test func mutationDuringRequestIsSentOnTheNextCheck() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        uploader.handler = { entries in
            _ = try await store.record(entry(score: 1))
            return Set(entries.map(\.uploadID))
        }
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokenStore())
        try await sync.syncPendingVisits()
        #expect(try await store.pending().first?.score == 1)
        uploader.handler = nil
        try await sync.syncPendingVisits()
        #expect(uploader.calls.count == 2)
        #expect(try await store.pending().isEmpty)
    }

    @Test func changedSessionDoesNotAcknowledgeOldRequest() async throws {
        let database = try AppDatabase.inMemory()
        let store = HexVisitLogStore(database: database)
        let infos = HexInfoStore(database: database)
        _ = try await store.record(entry())
        let tokens = tokenStore()
        let uploader = VisitUploadSession()
        uploader.hexInfos = [HexInfo(cell: entry().cell, totals: HexTotals(totalVisits: 8, rivalScore: 1), userVisit: nil)]
        uploader.handler = { entries in
            tokens.save("different-session")
            return Set(entries.map(\.uploadID))
        }
        let sync = HexVisitSyncService(store: store, hexInfoStore: infos, uploader: uploader.service, tokenStore: tokens)
        try await sync.syncPendingVisits()
        #expect(try await store.pending().count == 1)
        #expect(try await infos.info(for: entry().cell) == nil)
    }

    @Test func overlappingChecksDoNotDuplicateRequests() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokenStore())
        uploader.handler = { entries in
            try await sync.syncPendingVisits()
            return Set(entries.map(\.uploadID))
        }
        try await sync.syncPendingVisits()
        #expect(uploader.calls.count == 1)
    }

    @Test func periodicChecksContinueAfterNetworkFailure() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        uploader.handler = { _ in throw URLError(.notConnectedToInternet) }
        var waits = 0
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokenStore()) {
            waits += 1
            if waits == 2 { throw CancellationError() }
            #expect(try await store.pending().count == 1)
            uploader.handler = nil
        }
        await sync.run()
        #expect(uploader.calls.count == 2)
        #expect(try await store.pending().isEmpty)
    }

}

extension HexVisitSyncServiceTests {
    @Test(.timeLimit(.minutes(1)))
    func newDailyHexWakesSleepingSyncLoop() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        var waits = 0
        var sync: HexVisitSyncService!
        sync = HexVisitSyncService(
            store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()),
            uploader: uploader.service, tokenStore: tokenStore(), waitForNextCheck: {
                waits += 1
                if waits > 1 { throw CancellationError() }
                _ = try await store.record(entry(cell: 0x8A283082872FFFF))
                sync.requestImmediateSync()
                let suspended = AsyncStream<Void> { _ in }
                for await _ in suspended {}
            }
        )
        await sync.run()
        #expect(uploader.calls.count == 2)
        #expect(try await store.pending().isEmpty)
    }

    @Test func requestsDuringUploadCoalesceIntoOneFollowUpPass() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        let sync = HexVisitSyncService(
            store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()),
            uploader: uploader.service, tokenStore: tokenStore(), waitForNextCheck: { throw CancellationError() }
        )
        uploader.handler = { entries in
            if uploader.calls.count == 1 {
                _ = try await store.record(entry(cell: 0x8A283082872FFFF))
                sync.requestImmediateSync()
                sync.requestImmediateSync()
                sync.requestImmediateSync()
            }
            return Set(entries.map(\.uploadID))
        }
        await sync.run()
        #expect(uploader.calls.count == 2)
        #expect(try await store.pending().isEmpty)
    }

    @Test func immediateRequestsOutsideForegroundRunLeaveVisitsBatched() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        let sync = HexVisitSyncService(
            store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()),
            uploader: uploader.service, tokenStore: tokenStore(), waitForNextCheck: { throw CancellationError() }
        )
        sync.requestImmediateSync()
        #expect(uploader.calls.isEmpty)
        #expect(try await store.pending().count == 1)
        await sync.run()
        #expect(uploader.calls.count == 1)
        _ = try await store.record(entry(cell: 0x8A283082872FFFF))
        sync.requestImmediateSync()
        #expect(uploader.calls.count == 1)
        #expect(try await store.pending().count == 1)
        await sync.run()
        #expect(uploader.calls.count == 2)
    }

    @Test(.timeLimit(.minutes(1)))
    func cancellingForegroundRunStopsImmediateRequests() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        let (ready, continuation) = AsyncStream<Void>.makeStream()
        defer { continuation.finish() }
        let sync = HexVisitSyncService(
            store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()),
            uploader: uploader.service, tokenStore: tokenStore(), waitForNextCheck: {
                continuation.yield(())
                try await Task.sleep(for: .seconds(600))
            }
        )
        let runner = Task { await sync.run() }
        var iterator = ready.makeAsyncIterator()
        _ = await iterator.next()
        runner.cancel()
        await runner.value
        _ = try await store.record(entry(cell: 0x8A283082872FFFF))
        sync.requestImmediateSync()
        #expect(uploader.calls.count == 1)
        #expect(try await store.pending().count == 1)
    }

    @Test func runChecksImmediatelyThenAgainAfterTheInterval() async throws {
        let store = HexVisitLogStore(database: try AppDatabase.inMemory())
        _ = try await store.record(entry())
        let uploader = VisitUploadSession()
        var waits = 0
        let sync = HexVisitSyncService(store: store, hexInfoStore: HexInfoStore(database: try AppDatabase.inMemory()), uploader: uploader.service, tokenStore: tokenStore()) {
            waits += 1
            if waits == 2 { throw CancellationError() }
            #expect(uploader.calls.count == 1)
            _ = try await store.record(entry(cell: 0x8A283082872FFFF))
        }
        await sync.run()
        #expect(waits == 2)
        #expect(uploader.calls.count == 2)
        #expect(try await store.pending().isEmpty)
    }
}
