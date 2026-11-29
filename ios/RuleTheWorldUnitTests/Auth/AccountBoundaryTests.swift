import ASKCore
import Foundation
import GRDB
import Testing
@testable import RuleTheWorld

actor AccountRequestGate {
    private var started = false
    private var released = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiters: [CheckedContinuation<Void, Never>] = []

    func suspend() async {
        started = true
        startWaiters.forEach { $0.resume() }
        startWaiters.removeAll()
        if !released {
            await withCheckedContinuation { releaseWaiters.append($0) }
        }
    }

    func waitUntilStarted() async {
        if !started {
            await withCheckedContinuation { startWaiters.append($0) }
        }
    }

    func release() {
        released = true
        releaseWaiters.forEach { $0.resume() }
        releaseWaiters.removeAll()
    }
}

nonisolated private final class AccountResetFailure: @unchecked Sendable {
    private let lock = NSLock()
    private var failing = true

    func allowReset() { lock.withLock { failing = false } }

    func reset(_ database: AppDatabase) throws {
        try lock.withLock {
            if failing { throw URLError(.cannotWriteToFile) }
            try database.erase()
        }
    }
}

@MainActor
struct AccountBoundaryTests {
    private let cell = HexCell(rawValue: 0x8A283082876FFFF)

    private func tokens(_ token: String? = "account-a") -> AuthTokenStore {
        let store = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        if let token { store.save(token) }
        return store
    }

    private func network() -> FakeURLSession {
        FakeURLSession { request in
            let response = HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: nil,
                headerFields: ["set-auth-token": "account-b"]
            )!
            return (Data(#"{"visits":[]}"#.utf8), response)
        }
    }

    private func manager(
        database: AppDatabase, tokens: AuthTokenStore, visits: HexInfoStore? = nil,
        session: FakeURLSession? = nil, defaults: UserDefaults? = nil,
        erase: (@Sendable () throws -> Void)? = nil
    ) -> AuthManager {
        let http = session ?? network()
        return AuthManager(
            service: AuthService(urlSession: http),
            authenticatedService: AuthenticatedService(tokenStore: tokens, urlSession: http),
            tokenStore: tokens, database: database, visitStore: visits,
            defaults: defaults, eraseDatabase: erase
        )
    }

    @Test func invalidatedGenerationNeverBecomesCurrentAgain() throws {
        let session = AccountSession()
        let previous = session.id
        session.invalidate()
        #expect(session.id == nil)
        session.activate()
        #expect(!session.isCurrent(previous))
        #expect(throws: CancellationError.self) {
            try session.withCurrent(previous) { Issue.record("Stale operation ran") }
        }
    }

    @Test func signedOutSQLReadsAndWritesAreRejected() async throws {
        let database = try AppDatabase.inMemory()
        database.session.invalidate()
        await #expect(throws: CancellationError.self) {
            try await database.write { db in try db.execute(sql: "CREATE TABLE unexpected (value TEXT)") }
        }
        await #expect(throws: CancellationError.self) {
            _ = try await database.read { db in try HexInfo.fetchCount(db) }
        }
        database.session.activate()
        let exists = try await database.read { db in try db.tableExists("unexpected") }
        #expect(!exists)
    }

    @Test func logoutErasesAllTablesAndSharedCachesBeforeNextLogin() async throws {
        let database = try AppDatabase.inMemory()
        let visits = HexInfoStore(database: database)
        try await visits.recordVisit(cell)
        try database.writer.write { db in
            try db.execute(sql: "CREATE TABLE futureAccountData (value TEXT)")
            try db.execute(sql: "INSERT INTO futureAccountData VALUES ('private')")
        }
        let logs = HexVisitLogStore(database: database)
        _ = try await logs.record(HexVisitLog(
            timestamp: .now, cell: cell, latitude: 1, longitude: 2, speed: 1, score: 1
        ))
        let tokens = tokens()
        let auth = manager(database: database, tokens: tokens, visits: visits)
        let oldID = database.session.id
        await auth.signOut()
        #expect(tokens.token == nil)
        #expect(!auth.isSignedIn)
        #expect(visits.cachedInfos.isEmpty)
        #expect(visits.snapshot.states.isEmpty)
        #expect(try database.writer.read { db in try !db.tableExists("futureAccountData") })
        #expect(try database.writer.read { db in try HexVisitLog.fetchCount(db) } == 0)
        #expect(try database.writer.read { db in try HexInfo.fetchCount(db) } == 0)
        try await auth.signIn(email: "b@example.com", password: "password")
        #expect(auth.isSignedIn)
        #expect(!database.session.isCurrent(oldID))
        #expect(try await visits.visit(for: cell) == nil)
        #expect(try await logs.pending().isEmpty)
    }

    @Test func signedOutLaunchErasesOrphanedDataButValidSessionRelaunchPreservesIt() async throws {
        let database = try AppDatabase.inMemory()
        let visits = HexInfoStore(database: database)
        try await visits.recordVisit(cell)
        let continuing = manager(database: database, tokens: tokens(), visits: visits)
        #expect(continuing.isSignedIn)
        #expect(try await visits.visit(for: cell) != nil)
        let signedOut = manager(database: database, tokens: tokens(nil), visits: visits)
        #expect(!signedOut.isSignedIn)
        #expect(visits.snapshot.states.isEmpty)
        #expect(try database.writer.read { db in try HexInfo.fetchCount(db) } == 0)
    }

    @Test func cleanupFailureBlocksLoginUntilRetrySucceeds() async throws {
        let database = try AppDatabase.inMemory()
        let failure = AccountResetFailure()
        let tokens = tokens()
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let auth = manager(
            database: database, tokens: tokens, defaults: defaults, erase: { try failure.reset(database) }
        )
        await auth.signOut()
        #expect(auth.cleanupError != nil)
        #expect(defaults.bool(forKey: AuthManager.cleanupRequiredKey))
        #expect(tokens.token == nil)
        #expect(database.session.id == nil)
        await #expect(throws: (any Error).self) {
            try await auth.signIn(email: "b@example.com", password: "password")
        }
        #expect(!auth.isSignedIn)
        failure.allowReset()
        await auth.signOut()
        #expect(auth.cleanupError == nil)
        #expect(!defaults.bool(forKey: AuthManager.cleanupRequiredKey))
        try await auth.signIn(email: "b@example.com", password: "password")
        #expect(auth.isSignedIn)
    }

    @Test func interruptedCleanupOverridesStoredTokenOnStartup() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        defaults.set(true, forKey: AuthManager.cleanupRequiredKey)
        let database = try AppDatabase.inMemory()
        let visits = HexInfoStore(database: database)
        try await visits.recordVisit(cell)
        let tokens = tokens()
        let auth = manager(database: database, tokens: tokens, visits: visits, defaults: defaults)
        #expect(!auth.isSignedIn)
        #expect(tokens.token == nil)
        #expect(!defaults.bool(forKey: AuthManager.cleanupRequiredKey))
        #expect(try database.writer.read { db in try HexInfo.fetchCount(db) } == 0)
    }

    @Test func lateLoginCannotResurrectLoggedOutSession() async throws {
        let gate = AccountRequestGate()
        let http = FakeURLSession { request in
            await gate.suspend()
            return (Data(), HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: nil,
                headerFields: ["set-auth-token": "late-token"]
            )!)
        }
        let database = try AppDatabase.inMemory()
        let tokens = tokens(nil)
        let auth = manager(database: database, tokens: tokens, session: http)
        let login = Task { try await auth.signIn(email: "a@example.com", password: "password") }
        await gate.waitUntilStarted()
        await auth.signOut()
        await gate.release()
        await #expect(throws: CancellationError.self) { try await login.value }
        #expect(!auth.isSignedIn)
        #expect(tokens.token == nil)
    }

    @Test func lateProfileResponseCannotRepopulateNextAccountsCache() async throws {
        let gate = AccountRequestGate()
        let http = FakeURLSession { request in
            await gate.suspend()
            return (Data(#"{"user":{"id":"account-a"},"visited":99}"#.utf8),
                    HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let database = try AppDatabase.inMemory()
        let tokens = tokens()
        let cache = ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore())
        let profiles = ProfileService(
            service: AuthenticatedService(tokenStore: tokens, urlSession: http),
            store: cache, session: database.session
        )
        let request = Task { try await profiles.fetchProfile() }
        await gate.waitUntilStarted()
        let auth = manager(database: database, tokens: tokens)
        await auth.signOut()
        try await auth.signIn(email: "b@example.com", password: "password")
        await gate.release()
        await #expect(throws: CancellationError.self) { _ = try await request.value }
        #expect(cache.summary == nil)
    }

    @Test func lateDetailResponseCannotRestorePreviousAccountsHexes() async throws {
        let gate = AccountRequestGate()
        let provider = DelayedTotals(gate: gate, info: HexInfo(
            cell: cell, totals: nil, userVisit: HexVisit(lastVisit: .now, score: 99, lastScore: 1)
        ))
        let database = try AppDatabase.inMemory()
        let visits = HexInfoStore(database: database)
        let model = HexCellDetailViewModel(
            cell: cell, store: visits, logStore: HexVisitLogStore(database: database), totalsProvider: provider
        )
        await gate.waitUntilStarted()
        let auth = manager(database: database, tokens: tokens(), visits: visits)
        await auth.signOut()
        try await auth.signIn(email: "b@example.com", password: "password")
        await gate.release()
        await model.initialLoadTask?.value
        #expect(try await visits.visit(for: cell) == nil)
    }
}

@MainActor
private final class DelayedTotals: HexTotalsProviding {
    let gate: AccountRequestGate
    let info: HexInfo
    private var requested = false

    init(gate: AccountRequestGate, info: HexInfo) {
        self.gate = gate
        self.info = info
    }

    func totals(for cells: [HexCell]) async throws -> [HexInfo] {
        guard !requested else { return [] }
        requested = true
        await gate.suspend()
        return [info]
    }
}
