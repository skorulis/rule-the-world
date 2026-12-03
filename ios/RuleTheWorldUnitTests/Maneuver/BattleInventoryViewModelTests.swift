import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct BattleInventoryViewModelTests {
    private let cell = HexCell(rawValue: 0x8a2830828767fff)
    private let other = HexCell(rawValue: 0x8a2830828760fff)
    private let catalog = Data(#"""
        [{"id":10,"type":"attack","rarity":"common","bonus":0,"squares":1,"battleStrength":6,"description":"Battle"}]
        """#.utf8)

    private func preview(_ cell: HexCell, version: Int = 1) -> String {
        #"{"cell":"\#(cell.description)","eligible":true,"formulaVersion":\#(version),"attackerScore":0,"defenderScore":1,"attackerNeighbors":0,"defenderNeighbors":0}"#
    }

    private func makeModel(
        maneuverCount: Int = 1,
        handler: @escaping (URLRequest) async throws -> String
    ) async throws -> (ManeuverInventoryViewModel, HexInfoStore) {
        let database = try AppDatabase.inMemory()
        let store = HexInfoStore(database: database)
        try await store.restore([cell, other].map {
            HexInfo(cell: $0, totals: HexTotals(totalVisits: 1, rivalScore: 1), userVisit: nil)
        })
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("session")
        let service = AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            let body: String
            if request.url?.path == "/api/me" {
                body = #"{"powerups":{"10":\#(maneuverCount)}}"#
            } else {
                body = try await handler(request)
            }
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        let model = ManeuverInventoryViewModel(service: service,
                                              profileService: ProfileService(service: service,
                                                                             store: ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore()),
                                                                             session: database.session),
                                              catalog: ManeuverCatalog(data: catalog), store: store)
        model.mapWindowProvider = { [cell] }
        model.mapIsAtHexResolution = true
        await model.load()
        model.selectedItemID = 10
        return (model, store)
    }

    private func waitForPreview(_ model: ManeuverInventoryViewModel) async throws {
        for _ in 0..<100 {
            if model.battleProbabilityBasisPoints != nil { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw URLError(.timedOut)
    }

    @Test func lossSpendsInventoryWithoutOptimisticScoresOrCaptureCelebration() async throws {
        let gate = AccountRequestGate()
        var request: URLRequest?
        let (model, store) = try await makeModel { incoming in
            if incoming.url?.path == "/api/powerup/battle-preview" { return preview(cell) }
            request = incoming
            await gate.suspend()
            return #"""
                {"powerups":{},"visits":[{"cell":"8a2830828767fff",
                "totals":{"totalVisits":1,"rivalScore":1},"userVisit":null}],
                "battle":{"cell":"8a2830828767fff","outcome":"failure","probabilityBasisPoints":8571,"formulaVersion":1}}
                """#
        }
        #expect(!model.canUse)
        try await waitForPreview(model)
        #expect(model.selectedItem?.name == "Common Attack")
        #expect(model.mapEffect?.type == .attack)
        #expect(model.activationButtonTitle == "Attack 86%")
        #expect(model.battleStatusText == nil)
        let consume = Task { await model.consumeSelected() }
        await gate.waitUntilStarted()
        #expect(model.isConsuming)
        #expect(try await store.visit(for: cell) == nil)
        model.mapWindowProvider = { [other] }
        model.cameraMoved()
        let body = try JSONSerialization.jsonObject(with: #require(request?.httpBody)) as? [String: Any]
        #expect(body?["cells"] as? [String] == [cell.description])
        #expect((body?["battle"] as? [String: Int])?["probabilityBasisPoints"] == 8571)
        await gate.release()
        await consume.value
        #expect(model.items.isEmpty)
        #expect(model.message?.contains("Battle lost") == true)
        #expect(model.activatedItemID == nil)
        #expect(model.mapEffect?.battleOutcome == .failure)
        #expect(try await store.visit(for: cell) == nil)
    }

    @Test func successRestoresServerScoresWithoutCreatingWalkingVisits() async throws {
        let (model, store) = try await makeModel { request in
            if request.url?.path == "/api/powerup/battle-preview" { return preview(cell) }
            return #"""
                {"powerups":{},"visits":[{"cell":"8a2830828767fff","totals":{"totalVisits":1,"rivalScore":0},
                "userVisit":{"cell":"8a2830828767fff","total":0,"score":1,"lastScore":0,"battlePenalty":0,
                "lastVisit":"1970-01-01T00:00:00Z"}}],
                "battle":{"cell":"8a2830828767fff","outcome":"success","probabilityBasisPoints":8571,"formulaVersion":1}}
                """#
        }
        try await waitForPreview(model)
        await model.consumeSelected()
        #expect(try await store.visit(for: cell)?.score == 1)
        #expect(try await store.visit(for: cell)?.total == 0)
        #expect(model.message?.contains("tile captured") == true)
        #expect(model.mapEffect?.battleOutcome == .success)
    }

    @Test func confirmedOutcomeIsNotImmediatelyReplacedWhenMoreBattlesRemain() async throws {
        let (model, _) = try await makeModel(maneuverCount: 2) { request in
            if request.url?.path == "/api/powerup/battle-preview" { return preview(cell) }
            return #"""
                {"powerups":{"10":1},"visits":[],
                "battle":{"cell":"8a2830828767fff","outcome":"failure","probabilityBasisPoints":8571,"formulaVersion":1}}
                """#
        }
        try await waitForPreview(model)
        await model.consumeSelected()
        #expect(model.selectedItem?.count == 1)
        #expect(model.mapEffect?.phase == .confirmed)
        #expect(model.mapEffect?.battleOutcome == .failure)
        #expect(!model.canUse)
    }

    @Test func deselectionDiscardsAnInFlightPreview() async throws {
        let gate = AccountRequestGate()
        let (model, _) = try await makeModel { _ in
            await gate.suspend()
            return preview(cell)
        }
        await gate.waitUntilStarted()
        model.selectedItemID = nil
        await gate.release()
        for _ in 0..<10 { await Task.yield() }
        #expect(model.battlePreview == nil)
        #expect(model.battleProbabilityBasisPoints == nil)
    }

    @Test func panningDiscardsAnOlderTargetResponse() async throws {
        let gate = AccountRequestGate()
        let (model, _) = try await makeModel { request in
            let target = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "cell" }?.value
            if target == cell.description {
                await gate.suspend()
                return preview(cell)
            }
            return preview(other)
        }
        await gate.waitUntilStarted()
        model.mapWindowProvider = { [other] }
        model.cameraMoved()
        try await waitForPreview(model)
        await gate.release()
        for _ in 0..<10 { await Task.yield() }
        #expect(model.battlePreview?.cell == other)
        #expect(model.mapEffect?.cells == [other])
        model.selectedItemID = nil
    }

    @Test func accountChangeDiscardsAnInFlightPreview() async throws {
        let gate = AccountRequestGate()
        let (model, store) = try await makeModel { _ in
            await gate.suspend()
            return preview(cell)
        }
        await gate.waitUntilStarted()
        store.session.invalidate()
        store.clearCache()
        store.session.activate()
        await gate.release()
        for _ in 0..<10 { await Task.yield() }
        #expect(model.battlePreview == nil)
        #expect(!model.canUse)
    }
}
