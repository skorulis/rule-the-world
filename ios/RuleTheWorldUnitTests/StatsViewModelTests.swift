import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct StatsViewModelTests {
    private func makeModel(
        handler: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)
    ) throws -> (StatsViewModel, AppDatabase) {
        let database = try AppDatabase.inMemory()
        let tokenStore = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokenStore.save("session-token")
        let service = AuthenticatedService(tokenStore: tokenStore, urlSession: FakeURLSession(handler: handler))
        return (StatsViewModel(service: service, session: database.session), database)
    }

    private static func ok(_ request: URLRequest, _ json: String) -> (Data, URLResponse) {
        (Data(json.utf8),
         HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    @Test func loadsStatsFromTheStatsEndpoint() async throws {
        let (model, _) = try makeModel { request in
            #expect(request.url?.path == "/api/me/stats")
            return Self.ok(request, """
                {"player":{"daysPlayed":12,"totalVisits":340,"coinsEarned":1250,"boxesPurchased":3,
                "currentStreak":4,"regionsVisited":{"suburb":8,"state":2,"country":1}},
                "game":{"totalPlayers":57,"totalTilesVisited":12040}}
                """)
        }
        await model.load()
        #expect(model.stats?.daysPlayed == 12)
        #expect(model.stats?.totalVisits == 340)
        #expect(model.stats?.totalPlayers == 57)
        #expect(model.message == nil)
        #expect(model.hasLoaded)
    }

    @Test func failedLoadShowsRetryMessage() async throws {
        let (model, _) = try makeModel { _ in throw URLError(.notConnectedToInternet) }
        await model.load()
        #expect(model.stats == nil)
        #expect(model.message != nil)
        #expect(model.hasLoaded)
    }

    @Test func cancelledLoadDoesNotPublishData() async throws {
        let (model, _) = try makeModel { request in
            withUnsafeCurrentTask { $0?.cancel() }
            return Self.ok(request, #"{"player":{"daysPlayed":5},"game":{}}"#)
        }
        let task = Task { await model.load() }
        await task.value
        #expect(model.stats == nil)
    }

    @Test func invalidatedSessionDoesNotPublishData() async throws {
        let (model, database) = try makeModel { request in
            Self.ok(request, #"{"player":{"daysPlayed":5},"game":{}}"#)
        }
        let session = database.session
        let task = Task {
            let fetch = Task { await model.load() }
            session.invalidate()
            await fetch.value
        }
        await task.value
        #expect(model.stats == nil)
    }
}
