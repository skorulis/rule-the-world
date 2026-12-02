import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct GameplayAnalyticsTests {
    private func makeService(body: String, status: Int = 200,
                             gate: AccountRequestGate? = nil) -> AuthenticatedService {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("session-token")
        return AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            await gate?.suspend()
            return (Data(body.utf8), HTTPURLResponse(
                url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        })
    }

    private func profile(_ service: AuthenticatedService, session: AccountSession) -> ProfileService {
        ProfileService(service: service, store: ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore()),
                       session: session)
    }

    @Test func stipendReportsConfirmedAmount() async {
        let recorder = RecordingAnalyticsTransport()
        let session = AccountSession()
        let service = makeService(body: #"{"stipend":10,"coins":30}"#)
        let model = StipendViewModel(service: service, profileService: profile(service, session: session),
                                     analytics: AnalyticsService(transport: recorder))
        _ = await model.collect()
        #expect(recorder.eventNames == ["stipend_attempted", "stipend_succeeded"])
        #expect(recorder.events.last?.properties["count"] as? Int == 10)
    }

    @Test func stipendReportsFailureWithoutSuccess() async {
        let recorder = RecordingAnalyticsTransport()
        let service = makeService(body: "{}", status: 500)
        let model = StipendViewModel(service: service, profileService: profile(service, session: AccountSession()),
                                     analytics: AnalyticsService(transport: recorder))
        _ = await model.collect()
        #expect(recorder.eventNames == ["stipend_attempted", "stipend_failed"])
    }

    @Test func delayedStipendDoesNotEmitAgainstNextAccount() async {
        let recorder = RecordingAnalyticsTransport()
        let session = AccountSession()
        let gate = AccountRequestGate()
        let service = makeService(body: #"{"stipend":10,"coins":30}"#, gate: gate)
        let model = StipendViewModel(service: service, profileService: profile(service, session: session),
                                     analytics: AnalyticsService(transport: recorder))
        let task = Task { await model.collect() }
        await gate.waitUntilStarted()
        session.invalidate()
        session.activate()
        await gate.release()
        _ = await task.value
        #expect(recorder.eventNames == ["stipend_attempted"])
        #expect(model.collected == nil)
    }

    @Test func delayedPurchaseDoesNotEmitAgainstNextAccount() async throws {
        let recorder = RecordingAnalyticsTransport()
        let session = AccountSession()
        let gate = AccountRequestGate()
        let service = makeService(body: #"{"rewards":[],"powerups":{},"coins":80}"#, gate: gate)
        let catalog = LootBoxCatalog(data: Data(#"""
            [{"id":1,"name":"Box","cost":10,"rarity":"common","rewardCount":1,"odds":{"common":1}}]
            """#.utf8))
        let model = ShopViewModel(service: service, profileService: profile(service, session: session),
                                  lootBoxes: catalog, analytics: AnalyticsService(transport: recorder))
        let box = try #require(model.boxes.first)
        let task = Task { await model.purchase(box: box, count: 1) }
        await gate.waitUntilStarted()
        session.invalidate()
        session.activate()
        await gate.release()
        await task.value
        #expect(recorder.eventNames == ["loot_box_purchase_attempted"])
        #expect(model.openedBox == nil)
    }
}
