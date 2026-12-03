import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct ShopViewModelTests {
    private let boxData = Data(#"""
        [{"id":1,"name":"Common Reward Box","cost":10,"rarity":"common",
          "rewardCount":1,"odds":{"common":0.95,"rare":0.05}}]
        """#.utf8)

    private func makeModel(
        seededBody: String? = nil,
        analytics: AnalyticsService? = nil,
        handler: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)
    ) -> ShopViewModel {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("session-token")
        let service = AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession(handler: handler))
        let store = ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore())
        if let seededBody,
           let summary = try? JSONDecoder().decode(ProfileSummary.self, from: Data(seededBody.utf8)) {
            store.save(summary)
        }
        let profileService = ProfileService(service: service, store: store, session: AccountSession())
        return ShopViewModel(
            service: service, profileService: profileService, lootBoxes: LootBoxCatalog(data: boxData),
            analytics: analytics)
    }

    private func ok(_ request: URLRequest, body: String) -> (Data, URLResponse) {
        (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    @Test func purchaseAnalyticsReportsConfirmedOutcomeAndCoinCost() async throws {
        let recorder = RecordingAnalyticsTransport()
        let model = makeModel(analytics: AnalyticsService(transport: recorder)) { request in
            ok(request, body: #"{"rewards":[],"powerups":{},"coins":80}"#)
        }
        let box = try #require(model.boxes.first)
        await model.purchase(box: box, count: 2)
        #expect(recorder.eventNames == ["loot_box_purchase_attempted", "loot_box_purchase_succeeded"])
        #expect(recorder.events.last?.properties["coin_cost"] as? Int == 20)
        #expect(recorder.events.last?.properties["count"] as? Int == 2)
    }

    @Test func purchaseAnalyticsDoesNotReportSuccessForFailuresOrInvalidCounts() async throws {
        let recorder = RecordingAnalyticsTransport()
        let model = makeModel(analytics: AnalyticsService(transport: recorder)) { _ in
            throw URLError(.notConnectedToInternet)
        }
        let box = try #require(model.boxes.first)
        await model.purchase(box: box, count: 0)
        #expect(recorder.events.isEmpty)
        await model.purchase(box: box, count: 1)
        #expect(recorder.eventNames == ["loot_box_purchase_attempted", "loot_box_purchase_failed"])
    }

    @Test func exposesCatalogBoxes() {
        let model = makeModel { _ in throw URLError(.notConnectedToInternet) }
        #expect(model.boxes.map(\.name) == ["Common Reward Box"])
        #expect(model.coins == nil)
    }

    @Test func loadPopulatesCoinBalance() async {
        let model = makeModel { request in
            #expect(request.url?.path == "/api/me")
            return ok(request, body: #"{"coins":42}"#)
        }
        await model.load()
        #expect(model.coins == 42)
    }

    @Test func loadFallsBackToCachedBalanceWhenFetchFails() async {
        let model = makeModel(seededBody: #"{"coins":42}"#) { _ in
            throw URLError(.notConnectedToInternet)
        }
        await model.load()
        #expect(model.coins == 42)
    }

    @Test func purchaseUpdatesCoinsAndOpensRewards() async {
        let model = makeModel { request in
            ok(request, body: """
                {"rewards":[{"id":1,"type":"infiltrate","rarity":"common","bonus":1,"squares":3,"description":"+{bonus} troops"}],"powerups":{"1":1},"coins":80}
                """)
        }
        let box = try #require(model.boxes.first)
        await model.purchase(box: box, count: 1)
        #expect(model.coins == 80)
        #expect(model.openedBox?.box.id == 1)
        #expect(model.openedBox?.summary == "Common Infiltrate")
        #expect(model.openedBox?.topRarity == .common)
        #expect(model.errorMessage == nil)
    }

    @Test func topRarityPicksHighestRewardRarity() async {
        let model = makeModel { request in
            ok(request, body: """
                {"rewards":[
                    {"id":1,"type":"infiltrate","rarity":"common","bonus":1,"squares":3,"description":"+{bonus} troops"},
                    {"id":2,"type":"defend","rarity":"epic","bonus":2,"squares":5,"description":"+{bonus} troops"
                    }
                ],"powerups":{"1":1,"2":1},"coins":0}
                """)
        }
        let box = try #require(model.boxes.first)
        await model.purchase(box: box, count: 1)
        #expect(model.openedBox?.topRarity == .epic)
    }

    @Test func purchaseAggregatesDuplicateRewards() async {
        let reward = #"{"id":1,"type":"infiltrate","rarity":"common","bonus":1,"squares":3,"description":"+{bonus} troops"}"#
        let model = makeModel { request in
            ok(request, body: #"{"rewards":[\#(reward),\#(reward)],"powerups":{"1":2},"coins":0}"#)
        }
        let box = try #require(model.boxes.first)
        await model.purchase(box: box, count: 2)
        #expect(model.openedBox?.summary == "Common Infiltrate ×2")
    }

    @Test func insufficientFundsDisablesButtons() async {
        let model = makeModel { request in ok(request, body: #"{"coins":15}"#) }
        await model.load()
        let box = try #require(model.boxes.first)
        #expect(model.canAfford(box, count: 1))
        #expect(!model.canAfford(box, count: 5))
    }

    @Test func serverErrorBecomesMessage() async {
        let model = makeModel { request in
            (Data(#"{"error":"Not enough coins"}"#.utf8),
             HTTPURLResponse(url: request.url!, statusCode: 409, httpVersion: nil, headerFields: nil)!)
        }
        let box = try #require(model.boxes.first)
        await model.purchase(box: box, count: 1)
        #expect(model.errorMessage == "Not enough coins")
        #expect(model.openedBox == nil)
    }
}
