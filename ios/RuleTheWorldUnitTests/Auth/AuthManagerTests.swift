import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct AuthManagerTests {
    private func makeStore(token: String? = nil) -> AuthTokenStore {
        let store = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        if let token { store.save(token) }
        return store
    }

    private func makeService(
        status: Int = 200, visitsStatus: Int = 200, visitsBody: String = "{\"visits\":[]}"
    ) -> FakeURLSession {
        FakeURLSession { request in
            if request.url?.path == "/api/hex-visits" {
                let response = HTTPURLResponse(
                    url: request.url!, statusCode: visitsStatus, httpVersion: nil, headerFields: nil
                )!
                return (Data(visitsBody.utf8), response)
            }
            let token = request.url?.path.contains("sign-up") == true ? "sign-up-token" : "sign-in-token"
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["set-auth-token": token]
            )!
            return (Data(), response)
        }
    }

    private func makeManager(
        service: FakeURLSession, tokenStore: AuthTokenStore, database: AppDatabase,
        visitStore: HexInfoStore? = nil,
        analytics: AnalyticsService? = nil
    ) -> AuthManager {
        AuthManager(
            service: AuthService(urlSession: service),
            authenticatedService: AuthenticatedService(tokenStore: tokenStore, urlSession: service),
            tokenStore: tokenStore, database: database, visitStore: visitStore, analytics: analytics
        )
    }

    @Test func analyticsRecordsAuthAndUserInitiatedLogoutBeforeReset() async throws {
        let recorder = RecordingAnalyticsTransport()
        let analytics = AnalyticsService(transport: recorder)
        let manager = makeManager(service: makeService(), tokenStore: makeStore(),
                                  database: try AppDatabase.inMemory(), analytics: analytics)
        #expect(recorder.calls.isEmpty)
        try await manager.signIn(email: "private@example.com", password: "private-password")
        await manager.signOut(userInitiated: true)
        #expect(recorder.calls == ["sign_in_attempted", "sign_in_succeeded", "signed_out", "reset"])
        #expect(recorder.events.first?.properties["provider"] as? String == "email")
        #expect(recorder.events.allSatisfy { !$0.properties.keys.contains("email") })
    }

    @Test func failedAuthEmitsNoSuccessOrCredentials() async throws {
        let recorder = RecordingAnalyticsTransport()
        let manager = makeManager(service: makeService(status: 401), tokenStore: makeStore(),
                                  database: try AppDatabase.inMemory(),
                                  analytics: AnalyticsService(transport: recorder))
        await #expect(throws: AuthError.self) {
            try await manager.signIn(email: "private@example.com", password: "private-password")
        }
        #expect(recorder.eventNames == ["sign_in_attempted", "sign_in_failed"])
        #expect(recorder.events.last?.properties["failure_category"] as? String == "authentication")
    }

    @Test func signedOutLaunchOnlyResetsPersistedIdentifiedSession() throws {
        let recorder = RecordingAnalyticsTransport()
        recorder.identifiedUserID = "previous-account"
        let analytics = AnalyticsService(transport: recorder)
        _ = makeManager(service: makeService(), tokenStore: makeStore(),
                        database: try AppDatabase.inMemory(), analytics: analytics)
        _ = makeManager(service: makeService(), tokenStore: makeStore(),
                        database: try AppDatabase.inMemory(), analytics: analytics)
        #expect(recorder.calls == ["reset"])
    }

    @Test func failedLogoutCleanupStillResetsAnalytics() async throws {
        let recorder = RecordingAnalyticsTransport()
        let tokens = makeStore(token: "existing")
        let session = makeService()
        let manager = AuthManager(
            service: AuthService(urlSession: session),
            authenticatedService: AuthenticatedService(tokenStore: tokens, urlSession: session),
            tokenStore: tokens, database: try AppDatabase.inMemory(),
            eraseDatabase: { throw URLError(.cannotWriteToFile) }, analytics: AnalyticsService(transport: recorder))
        await manager.signOut(userInitiated: true)
        #expect(manager.cleanupError != nil)
        #expect(recorder.calls == ["signed_out", "reset"])
    }

    @Test func continuingSessionIdentifiesCachedAccountWithoutReset() throws {
        let recorder = RecordingAnalyticsTransport()
        let tokens = makeStore(token: "existing")
        let session = makeService()
        let profiles = ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore())
        profiles.save(try JSONDecoder().decode(ProfileSummary.self, from: Data(#"{"user":{"id":"account-a"}}"#.utf8)))
        let manager = AuthManager(
            service: AuthService(urlSession: session),
            authenticatedService: AuthenticatedService(tokenStore: tokens, urlSession: session),
            tokenStore: tokens, database: try AppDatabase.inMemory(), profileStore: profiles,
            analytics: AnalyticsService(transport: recorder))
        #expect(manager.isSignedIn)
        #expect(recorder.calls == ["identify:account-a"])
    }

    @Test func bannerSetupCompletionIsNotDuplicated() async throws {
        let recorder = RecordingAnalyticsTransport()
        let manager = makeManager(service: makeService(), tokenStore: makeStore(),
                                  database: try AppDatabase.inMemory(),
                                  analytics: AnalyticsService(transport: recorder))
        try await manager.signUp(name: "Private Name", email: "private@example.com", password: "private")
        manager.completeBannerSetup()
        manager.completeBannerSetup()
        #expect(recorder.eventNames == ["sign_up_attempted", "sign_up_succeeded", "banner_setup_completed"])
    }

    @Test func startsSignedOutWithoutStoredToken() throws {
        let manager = makeManager(
            service: makeService(),
            tokenStore: makeStore(),
            database: try AppDatabase.inMemory()
        )
        #expect(manager.isSignedIn == false)
    }

    @Test func startsSignedInWithStoredToken() throws {
        let manager = makeManager(
            service: makeService(),
            tokenStore: makeStore(token: "existing"),
            database: try AppDatabase.inMemory()
        )
        #expect(manager.isSignedIn == true)
    }

    @Test func signInStoresTokenAndMarksSignedIn() async throws {
        let store = makeStore()
        let manager = makeManager(
            service: makeService(),
            tokenStore: store,
            database: try AppDatabase.inMemory()
        )

        try await manager.signIn(email: "a@b.c", password: "pw")

        #expect(manager.isSignedIn == true)
        #expect(store.token == "sign-in-token")
    }

    @Test func signUpStoresTokenAndMarksSignedIn() async throws {
        let store = makeStore()
        let manager = makeManager(
            service: makeService(),
            tokenStore: store,
            database: try AppDatabase.inMemory()
        )

        try await manager.signUp(name: "Alex", email: "a@b.c", password: "pw")

        #expect(manager.isSignedIn == true)
        #expect(store.token == "sign-up-token")
    }

    @Test func failedSignInStaysSignedOut() async throws {
        let store = makeStore()
        let manager = makeManager(
            service: makeService(status: 401),
            tokenStore: store,
            database: try AppDatabase.inMemory()
        )

        await #expect(throws: AuthError.self) {
            try await manager.signIn(email: "a@b.c", password: "bad")
        }

        #expect(manager.isSignedIn == false)
        #expect(store.token == nil)
    }

    @Test func signInRestoresVisitsAndRefreshesSharedSnapshot() async throws {
        let database = try AppDatabase.inMemory()
        let visits = HexInfoStore(database: database)
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        let manager = makeManager(
            service: makeService(visitsBody: """
                {"visits":[{"totals":{"totalVisits":105,"rivalScore":30.25},"userVisit":{
                "cell":"8a283082876ffff","lastVisit":"2026-11-20T10:00:00.000Z",
                "score":12.5,"lastScore":0.5,"total":42}}]}
                """),
            tokenStore: makeStore(), database: database, visitStore: visits
        )

        try await manager.signIn(email: "a@b.c", password: "pw")

        #expect(try await visits.visit(for: cell)?.score == 12.5)
        #expect(try await visits.visit(for: cell)?.lastScore == 0.5)
        #expect(visits.snapshot.states[cell] != nil)
        #expect(try await HexVisitLogStore(database: database).all().isEmpty)
        #expect(manager.isSignedIn)
    }

    @Test func failedRestoreLeavesLoginRetryableWithoutSavingToken() async throws {
        let tokens = makeStore()
        let manager = makeManager(
            service: makeService(visitsStatus: 500), tokenStore: tokens,
            database: try AppDatabase.inMemory()
        )

        await #expect(throws: (any Error).self) {
            try await manager.signIn(email: "a@b.c", password: "pw")
        }

        #expect(!manager.isSignedIn)
        #expect(tokens.token == nil)
    }

    @Test func signInWhileSignedInPreservesExistingSession() async throws {
        let tokens = makeStore(token: "existing")
        let manager = makeManager(
            service: makeService(visitsStatus: 500), tokenStore: tokens,
            database: try AppDatabase.inMemory()
        )

        await #expect(throws: (any Error).self) {
            try await manager.signIn(email: "a@b.c", password: "pw")
        }

        #expect(manager.isSignedIn)
        #expect(tokens.token == "existing")
    }

    @Test func signOutClearsToken() async throws {
        let store = makeStore()
        let manager = makeManager(
            service: makeService(),
            tokenStore: store,
            database: try AppDatabase.inMemory()
        )
        try await manager.signIn(email: "a@b.c", password: "pw")

        await manager.signOut()

        #expect(manager.isSignedIn == false)
        #expect(store.token == nil)
    }

    @Test func signOutErasesDatabase() async throws {
        let database = try AppDatabase.inMemory()
        let visitStore = HexInfoStore(database: database)
        let cell = HexCell(rawValue: 0x8A283082876FFFF)
        try await visitStore.recordVisit(cell)
        let manager = makeManager(
            service: makeService(),
            tokenStore: makeStore(token: "existing"),
            database: database, visitStore: visitStore
        )

        await manager.signOut()

        #expect(visitStore.snapshot.states.isEmpty)
        #expect(visitStore.cachedInfos.isEmpty)
        database.session.activate()
        #expect(try await visitStore.visit(for: cell) == nil)
    }
}
