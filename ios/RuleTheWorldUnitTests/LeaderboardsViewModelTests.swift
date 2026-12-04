import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct LeaderboardsViewModelTests {
    private func makeModel(
        session: AccountSession = AccountSession(),
        handler: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)
    ) -> LeaderboardsViewModel {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("session-token")
        let service = AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession(handler: handler))
        return LeaderboardsViewModel(service: service, session: session)
    }

    private static func ok(_ request: URLRequest) -> (Data, URLResponse) {
        (Data(GlobalLeaderboardsTests.json.utf8),
         HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    @Test func loadsBothBoardsAndSwitchesTabsWithoutFetching() async {
        let model = makeModel { request in
            #expect(request.url?.path == "/api/leaderboards")
            #expect(request.httpMethod == "GET")
            return Self.ok(request)
        }
        #expect(model.selectedMetric == .troops)
        await model.load()
        #expect(model.hasLoaded)
        #expect(!model.isLoading)
        #expect(model.message == nil)
        #expect(model.selectedBoard?.leaders.count == 2)
        #expect(model.selectedBoard?.currentPlayer?.rank == 70)
        model.selectedMetric = .coinsEarned
        #expect(model.selectedBoard?.leaders.isEmpty == true)
        #expect(model.selectedBoard?.currentPlayer == nil)
        model.selectedMetric = .troops
        #expect(model.selectedBoard?.currentPlayer?.userId == "me")
    }

    @Test func failedLoadCanRetry() async {
        let attempts = LeaderboardAttempts()
        let model = makeModel { request in
            if await attempts.next() == 1 { throw URLError(.notConnectedToInternet) }
            return Self.ok(request)
        }
        await model.load()
        #expect(model.hasLoaded)
        #expect(model.leaderboards == nil)
        #expect(model.message != nil)
        await model.load()
        #expect(model.leaderboards != nil)
        #expect(model.message == nil)
    }

    @Test func failedRefreshPreservesPriorBoards() async {
        let attempts = LeaderboardAttempts()
        let model = makeModel { request in
            if await attempts.next() > 1 { throw URLError(.notConnectedToInternet) }
            return Self.ok(request)
        }
        await model.load()
        await model.load()
        #expect(model.selectedBoard?.currentPlayer?.rank == 70)
        #expect(model.message != nil)
        #expect(!model.isLoading)
    }

    @Test func cancelledLoadDoesNotPublish() async {
        let model = makeModel { request in
            withUnsafeCurrentTask { $0?.cancel() }
            return Self.ok(request)
        }
        await Task { await model.load() }.value
        #expect(model.leaderboards == nil)
        #expect(model.message == nil)
        #expect(!model.isLoading)
    }

    @Test func accountSwitchDuringRequestDoesNotPublish() async {
        let session = AccountSession()
        let model = makeModel(session: session) { request in
            session.invalidate()
            session.activate()
            return Self.ok(request)
        }
        await model.load()
        #expect(model.leaderboards == nil)
        #expect(!model.hasLoaded)
        await model.load()
        #expect(model.leaderboards == nil)
    }

    @Test func invalidatedSessionDoesNotPublishErrors() async {
        let session = AccountSession()
        let model = makeModel(session: session) { _ in
            session.invalidate()
            throw URLError(.notConnectedToInternet)
        }
        await model.load()
        #expect(model.message == nil)
        #expect(!model.hasLoaded)
    }

    @Test func concurrentLoadsOnlyRequestOnce() async {
        let gate = LeaderboardRequestGate()
        let attempts = LeaderboardAttempts()
        let model = makeModel { request in
            _ = await attempts.next()
            await gate.suspend()
            return Self.ok(request)
        }
        let first = Task { await model.load() }
        await gate.waitUntilStarted()
        await model.load()
        let count = await attempts.count
        #expect(count == 1)
        await gate.release()
        await first.value
        #expect(model.leaderboards != nil)
    }
}

private actor LeaderboardAttempts {
    private(set) var count = 0

    func next() -> Int {
        count += 1
        return count
    }
}

private actor LeaderboardRequestGate {
    private var started = false
    private var waiter: CheckedContinuation<Void, Never>?
    private var response: CheckedContinuation<Void, Never>?

    func suspend() async {
        await withCheckedContinuation { continuation in
            response = continuation
            started = true
            waiter?.resume()
            waiter = nil
        }
    }

    func waitUntilStarted() async {
        if started { return }
        await withCheckedContinuation { waiter = $0 }
    }

    func release() {
        response?.resume()
        response = nil
    }
}
