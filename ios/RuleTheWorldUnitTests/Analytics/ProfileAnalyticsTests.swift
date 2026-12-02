import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct ProfileAnalyticsTests {
    private func makeProfileService(session: AccountSession, analytics: AnalyticsService,
                                    body: String, gate: AccountRequestGate? = nil) -> ProfileService {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("session-token")
        let service = AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            await gate?.suspend()
            return (Data(body.utf8), HTTPURLResponse(
                url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        return ProfileService(service: service, store: ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore()),
                              session: session, analytics: analytics)
    }

    @Test func identifiesOnlyInternalUserID() async throws {
        let recorder = RecordingAnalyticsTransport()
        let profile = makeProfileService(session: AccountSession(), analytics: AnalyticsService(transport: recorder),
                                         body: #"{"user":{"id":"account-a","name":"Private Name"}}"#)
        _ = try await profile.fetchProfile()
        _ = try await profile.fetchProfile()
        #expect(recorder.calls == ["identify:account-a"])
    }

    @Test func missingUserIDDoesNotInventIdentity() async throws {
        let recorder = RecordingAnalyticsTransport()
        let profile = makeProfileService(session: AccountSession(), analytics: AnalyticsService(transport: recorder),
                                         body: #"{"user":{"name":"Private Name"}}"#)
        _ = try await profile.fetchProfile()
        #expect(recorder.calls.isEmpty)
    }

    @Test func delayedProfileDoesNotIdentifyPreviousAccount() async {
        let recorder = RecordingAnalyticsTransport()
        let analytics = AnalyticsService(transport: recorder)
        let session = AccountSession()
        let gate = AccountRequestGate()
        let profile = makeProfileService(session: session, analytics: analytics,
                                         body: #"{"user":{"id":"account-a"}}"#, gate: gate)
        let task = Task { try? await profile.fetchProfile() }
        await gate.waitUntilStarted()
        session.invalidate()
        analytics.reset()
        session.activate()
        analytics.identify("account-b")
        await gate.release()
        _ = await task.value
        #expect(recorder.calls == ["reset", "identify:account-b"])
    }
}
