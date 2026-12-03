import ASKCore
import Foundation
import MapKit
import Testing
@testable import RuleTheWorld

@MainActor
struct ManeuverInventoryViewModelTests {
    private let catalogData = Data(#"""
        [
          {"id":1,"type":"infiltrate","rarity":"common","bonus":1,"squares":3,"description":"+{bonus} troops to up to {squares} tiles"},
          {"id":2,"type":"infiltrate","rarity":"rare","bonus":2,"squares":5,"description":"+{bonus} troops to up to {squares} tiles"},
          {"id":3,"type":"defend","rarity":"common","bonus":1,"squares":3,"description":"+{bonus} troops to up to {squares} tiles"},
          {"id":4,"type":"defend","rarity":"rare","bonus":2,"squares":5,"description":"+{bonus} troops to up to {squares} tiles"},
          {"id":5,"type":"explore","rarity":"common","bonus":1,"squares":3,"description":"+{bonus} troops to up to {squares} tiles"},
          {"id":6,"type":"explore","rarity":"rare","bonus":2,"squares":5,"description":"+{bonus} troops to up to {squares} tiles"}
        ]
        """#.utf8)

    private let rivalOwnedCell = HexCell(rawValue: 0x8a2830828767fff)
    private let ownedCell = HexCell(rawValue: 0x8a2830828760fff)
    private let unvisitedCell = HexCell(rawValue: 0x8a2830828712fff)
    private let unclaimedCell = HexCell(rawValue: 0x8a2830828703fff)
    private let window = [HexCell(rawValue: 0x8a2830828767fff),
                          HexCell(rawValue: 0x8a2830828760fff),
                          HexCell(rawValue: 0x8a2830828712fff),
                          HexCell(rawValue: 0x8a2830828703fff), ]

    func makeStore() throws -> HexInfoStore {
        try HexInfoStore(database: AppDatabase.inMemory())
    }

    func seedStore(_ store: HexInfoStore) async throws {
        try await store.restore([
            HexInfo(cell: rivalOwnedCell,
                    totals: HexTotals(totalVisits: 3, rivalScore: 4),
                    userVisit: HexVisit(lastVisit: .distantPast, score: 2, lastScore: 0, total: 2)),
            HexInfo(cell: ownedCell,
                    totals: HexTotals(totalVisits: 4, rivalScore: 1),
                    userVisit: HexVisit(lastVisit: .distantPast, score: 5, lastScore: 0, total: 4)),
            HexInfo(cell: unvisitedCell,
                    totals: HexTotals(totalVisits: 2, rivalScore: 3),
                    userVisit: nil),
            HexInfo(cell: unclaimedCell,
                    totals: HexTotals(totalVisits: 0, rivalScore: 0),
                    userVisit: nil),
        ])
    }

    func makeModel(
        body: String,
        seededBody: String? = nil,
        profileFails: Bool = false,
        consumeStatus: Int = 200,
        consumeBody: String = #"{"powerups":{},"visits":[]}"#,
        store: HexInfoStore? = nil,
        analytics: AnalyticsService? = nil,
        onConsumeRequest: @escaping (URLRequest) -> Void = { _ in }
    ) throws -> ManeuverInventoryViewModel {
        let tokenStore = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokenStore.save("session-token")
        let session = FakeURLSession { request in
            let path = request.url?.path
            if path == "/api/me", profileFails { throw URLError(.notConnectedToInternet) }
            let status = path == "/api/powerup/consume" ? consumeStatus : 200
            if path == "/api/powerup/consume" { onConsumeRequest(request) }
            let responseBody = path == "/api/me" ? body : consumeBody
            return (Data(responseBody.utf8),
                    HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
        let service = AuthenticatedService(tokenStore: tokenStore, urlSession: session)
        let summaryStore = ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore())
        if let seededBody,
           let summary = try? JSONDecoder().decode(ProfileSummary.self, from: Data(seededBody.utf8)) {
            summaryStore.save(summary)
        }
        let store = try store ?? makeStore()
        let model = ManeuverInventoryViewModel(
            service: service,
            profileService: ProfileService(service: service, store: summaryStore, session: store.session),
            catalog: ManeuverCatalog(data: catalogData),
            store: store, analytics: analytics
        )
        model.mapWindowProvider = { self.window }
        model.mapIsAtHexResolution = true
        return model
    }

    func sentCells(_ request: URLRequest?) throws -> [String] {
        let payload = try #require(request?.httpBody)
        let body = try JSONSerialization.jsonObject(with: payload) as? [String: Any]
        return try #require(body?["cells"] as? [String])
    }

    @Test func maneuverAnalyticsContainsCountsNotTileIdentifiers() async throws {
        let recorder = RecordingAnalyticsTransport()
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(body: #"{"powerups":{"1":1}}"#, store: store,
                                  analytics: AnalyticsService(transport: recorder))
        await model.load()
        await model.consume(item: try #require(model.items.first))
        #expect(recorder.eventNames == ["power_up_attempted", "power_up_succeeded"])
        #expect(Set(try #require(recorder.events.last).properties.keys)
                == ["item_id", "tile_count", "item_type", "rarity"])
        #expect(recorder.events.last?.properties["item_type"] as? String == "infiltrate")
        #expect(recorder.events.last?.properties["tile_count"] as? Int == 2)
    }

    @Test func maneuverAnalyticsIgnoresGuardPathsAndReportsRejection() async throws {
        let recorder = RecordingAnalyticsTransport()
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(body: #"{"powerups":{"1":1}}"#, consumeStatus: 400,
                                  consumeBody: #"{"error":"rejected"}"#, store: store,
                                  analytics: AnalyticsService(transport: recorder))
        await model.load()
        let item = try #require(model.items.first)
        model.mapIsAtHexResolution = false
        await model.consume(item: item)
        #expect(recorder.events.isEmpty)
        model.mapIsAtHexResolution = true
        await model.consume(item: item)
        #expect(recorder.eventNames == ["power_up_attempted", "power_up_failed"])
    }

    @Test func staleManeuverFailureDoesNotRollBackIntoNextAccount() async throws {
        let recorder = RecordingAnalyticsTransport()
        let database = try AppDatabase.inMemory()
        let store = HexInfoStore(database: database)
        try await seedStore(store)
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("account-a")
        let gate = AccountRequestGate()
        let service = AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            if request.url?.path == "/api/powerup/consume" {
                await gate.suspend()
                throw URLError(.notConnectedToInternet)
            }
            return (Data(#"{"powerups":{"1":1}}"#.utf8),
                    HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        let model = ManeuverInventoryViewModel(
            service: service,
            profileService: ProfileService(
                service: service, store: ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore()),
                session: database.session
            ),
            catalog: ManeuverCatalog(data: catalogData), store: store,
            analytics: AnalyticsService(transport: recorder)
        )
        model.mapWindowProvider = { self.window }
        model.mapIsAtHexResolution = true
        await model.load()
        let item = try #require(model.items.first)
        let consume = Task { await model.consume(item: item) }
        await gate.waitUntilStarted()
        database.session.invalidate()
        try database.erase()
        store.clearCache()
        database.session.activate()
        let nextAccountInfo = HexInfo(
            cell: rivalOwnedCell, totals: nil,
            userVisit: HexVisit(lastVisit: .now, score: 42, lastScore: 1)
        )
        try await store.restore([nextAccountInfo])
        await gate.release()
        await consume.value
        #expect(try await store.visit(for: rivalOwnedCell)?.score == 42)
        #expect(recorder.eventNames == ["power_up_attempted"])
    }

    @Test func sortsByRarityThenNameAndResolvesDefinitions() async throws {
        let model = try makeModel(body: #"{"powerups":{"5":1,"1":4,"2":2}}"#)
        await model.load()
        #expect(model.items.map(\.id) == [5, 1, 2])
        #expect(model.items.map(\.count) == [1, 4, 2])
        #expect(model.totalCount == 7)
        #expect(model.items.first?.name == "Common Explore")
        #expect(model.items[1].name == "Common Infiltrate")
        #expect(model.items.last?.detail == "+2 troops to up to 5 tiles")
    }

    @Test func unknownIdsAreHidden() async throws {
        let model = try makeModel(body: #"{"powerups":{"99":1,"1":1}}"#)
        await model.load()
        #expect(model.items.map(\.id) == [1])
    }

    @Test func cachedSummaryPopulatesItemsWhenFetchFails() async throws {
        let model = try makeModel(
            body: "{}", seededBody: #"{"powerups":{"1":4,"2":2}}"#, profileFails: true)
        await model.load()
        #expect(model.items.map(\.id) == [1, 2])
        #expect(model.items.map(\.count) == [4, 2])
        #expect(model.totalCount == 6)
    }

    @Test func emptyInventoryAndFailuresYieldNoItems() async throws {
        let model = try makeModel(body: #"{"visited":5}"#)
        await model.load()
        #expect(model.items.isEmpty)
        #expect(model.totalCount == 0)
        let failingService = AuthenticatedService(
            tokenStore: AuthTokenStore(keyValueStore: InMemoryKeyValueStore()),
            urlSession: FakeURLSession { _ in throw URLError(.notConnectedToInternet) }
        )
        let failing = ManeuverInventoryViewModel(
            service: failingService,
            profileService: ProfileService(
                service: failingService, store: ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore()),
                session: AccountSession()),
            catalog: ManeuverCatalog(data: catalogData),
            store: try makeStore()
        )
        await failing.load()
        #expect(failing.items.isEmpty)
    }

    @Test func consumeSendsViableCellsAndUpdatesInventory() async throws {
        let store = try makeStore()
        try await seedStore(store)
        var captured: URLRequest?
        let model = try makeModel(
            body: #"{"powerups":{"1":2}}"#,
            store: store,
            consumeBody: #"{"powerups":{"1":1},"visits":[]}"#,
            onConsumeRequest: { captured = $0 }
        )
        await model.load()
        let item = try #require(model.items.first)

        await model.consume(item: item)

        #expect(captured?.url?.path == "/api/powerup/consume")
        let payload = try #require(captured?.httpBody)
        #expect((try JSONSerialization.jsonObject(with: payload) as? [String: Any])?["powerup"] as? Int == 1)
        // Common Attack wants 3 squares but only 2 qualify (rival-owned and
        // the unvisited-but-rival-scored hex), so the maneuver applies to both.
        #expect(try Set(sentCells(captured)) == Set([rivalOwnedCell, unvisitedCell].map(\.description)))
        #expect(model.items.map(\.count) == [1])
        #expect(model.message == nil)
        #expect(model.isConsuming == false)
    }

    @Test func defendAndExplorePickTheRightCells() async throws {
        let store = try makeStore()
        try await seedStore(store)
        var captured: [URLRequest] = []
        let model = try makeModel(
            body: #"{"powerups":{"3":1,"5":1}}"#,
            store: store,
            consumeBody: #"{"powerups":{},"visits":[]}"#,
            onConsumeRequest: { captured.append($0) }
        )
        await model.load()
        await model.consume(item: try #require(model.items.first { $0.id == 3 }))
        await model.consume(item: try #require(model.items.first { $0.id == 5 }))
        #expect(try sentCells(captured[0]) == [ownedCell.description])
        // Explore skips the unvisited-but-rival-scored hex; only the tile
        // where both scores are below 1 qualifies.
        #expect(try sentCells(captured[1]) == [unclaimedCell.description])
    }

    @Test func consumeRemovesExhaustedItems() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(
            body: #"{"powerups":{"1":1}}"#,
            store: store,
            consumeBody: #"{"powerups":{},"visits":[]}"#
        )
        await model.load()
        await model.consume(item: try #require(model.items.first))
        #expect(model.items.isEmpty)
        #expect(model.totalCount == 0)
    }

    @Test func consumeWithoutHexResolutionRefuses() async throws {
        var captured: URLRequest?
        let model = try makeModel(
            body: #"{"powerups":{"1":1}}"#,
            onConsumeRequest: { captured = $0 }
        )
        model.mapWindowProvider = { nil }
        model.mapIsAtHexResolution = false
        await model.load()
        #expect(model.canUse == false)
        await model.consume(item: try #require(model.items.first))
        #expect(model.mapEffect == nil)
        #expect(model.message == "Zoom in until tiles appear to use maneuvers.")
        #expect(model.items.map(\.count) == [1])
        #expect(captured == nil)
    }

    @Test func consumeWithoutViableCellsRefuses() async throws {
        var captured: URLRequest?
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(
            body: #"{"powerups":{"3":1}}"#,
            store: store,
            onConsumeRequest: { captured = $0 }
        )
        model.mapWindowProvider = { [self.rivalOwnedCell, self.unvisitedCell] }
        await model.load()
        await model.consume(item: try #require(model.items.first))
        #expect(model.mapEffect == nil)
        #expect(model.message == "No viable tiles in view — Common Defend was not used.")
        #expect(model.items.map(\.count) == [1])
        #expect(captured == nil)
    }

    @Test func consumeAppliesOptimisticallyThenRestoresServerScores() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(
            body: #"{"powerups":{"1":1}}"#,
            consumeBody: #"""
                {"powerups":{},"visits":[{"totals":{"totalVisits":3,"rivalScore":4},
                "userVisit":{"cell":"8a2830828767fff","lastVisit":"2026-11-20T10:00:00Z",
                "score":10,"lastScore":0.5,"total":2}}]}
                """#,
            store: store
        )
        await model.load()
        await model.consume(item: try #require(model.items.first))
        let info = try await store.info(for: rivalOwnedCell)
        // Optimistic bump would have been 3; the server's authoritative 10 wins.
        #expect(info?.userVisit?.score == 10)
    }

    @Test func consumeFailureRollsBackOptimisticScores() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(
            body: #"{"powerups":{"1":1}}"#,
            store: store,
            consumeStatus: 500,
            consumeBody: #"{"error":"Unable to use maneuver"}"#
        )
        await model.load()
        await model.consume(item: try #require(model.items.first))
        #expect(model.items.map(\.count) == [1])
        #expect(model.mapEffect == nil)
        #expect(model.message == "Unable to use maneuver")
        let info = try await store.info(for: rivalOwnedCell)
        #expect(info?.userVisit?.score == 2)
        let unvisited = try await store.info(for: unvisitedCell)
        #expect(unvisited?.userVisit == nil)
    }
}

extension ManeuverInventoryViewModelTests {
    @Test func activationTitleUsesEligibleCellsForEachType() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(body: #"{"powerups":{"1":1,"3":1,"5":1}}"#, store: store)
        await model.load()

        model.selectedItemID = 1
        #expect(model.activationButtonTitle == "Infiltrate 2 tiles")
        model.selectedItemID = 3
        #expect(model.activationButtonTitle == "Defend 1 tile")
        model.selectedItemID = 5
        #expect(model.activationButtonTitle == "Explore 1 tile")
    }

    @Test func activationCountIsCappedAndTracksWindowAndZoom() async throws {
        let model = try makeModel(body: #"{"powerups":{"5":1}}"#)
        await model.load()
        model.selectedItemID = 5
        model.mapWindowProvider = { self.window + [HexCell(rawValue: 0x8a2830828707fff)] }
        #expect(model.activationButtonTitle == "Explore 3 tiles")

        model.mapWindowProvider = { [self.unvisitedCell] }
        #expect(model.activationButtonTitle == "Explore 1 tile")
        model.mapWindowProvider = { nil }
        #expect(model.activationButtonTitle == "Explore 0 tiles")
        model.mapWindowProvider = { self.window }
        model.mapIsAtHexResolution = false
        #expect(model.selectedAffectedCellCount == 0)
    }

    @Test func activationCountTracksStoreChangesAndZeroEligibleCells() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(body: #"{"powerups":{"3":1}}"#, store: store)
        await model.load()
        model.selectedItemID = 3
        model.mapWindowProvider = { [self.rivalOwnedCell] }
        #expect(model.activationButtonTitle == "Defend 0 tiles")

        try await store.restore([
            HexInfo(cell: rivalOwnedCell,
                    totals: HexTotals(totalVisits: 3, rivalScore: 4),
                    userVisit: HexVisit(lastVisit: .distantPast, score: 5, lastScore: 0, total: 2)),
        ])
        #expect(model.activationButtonTitle == "Defend 1 tile")
        model.selectedItemID = nil
        #expect(model.selectedAffectedCellCount == 0)
    }

    @Test func selectionResolvesCurrentInventoryAndClearsWhenExhausted() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(body: #"{"powerups":{"1":1}}"#, store: store)
        await model.load()
        model.selectedItemID = 1
        #expect(model.selectedItem?.count == 1)

        await model.consumeSelected()

        #expect(model.selectedItem == nil)
        #expect(model.selectedItemID == nil)
        #expect(model.message == nil)
        #expect(model.activatedItemID == 1)
        #expect(model.mapEffect?.phase == .confirmed)
        #expect(model.mapEffect?.bonus == 1)
    }

    @Test func refreshClearsMissingSelection() async throws {
        let model = try makeModel(body: #"{"powerups":{"1":2}}"#)
        model.selectedItemID = 99
        await model.load()
        #expect(model.selectedItemID == nil)
        model.selectedItemID = 1
        await model.load()
        #expect(model.selectedItem?.count == 2)
    }

    @Test func zeroCountInventoryCannotRemainSelected() async throws {
        let model = try makeModel(body: #"{"powerups":{"1":0}}"#)
        model.selectedItemID = 1
        await model.load()
        #expect(model.items.isEmpty)
        #expect(model.selectedItemID == nil)
    }

    @Test func staleItemCannotBeConsumedAgain() async throws {
        let store = try makeStore()
        try await seedStore(store)
        var requests = 0
        let model = try makeModel(
            body: #"{"powerups":{"1":1}}"#, store: store,
            onConsumeRequest: { _ in requests += 1 }
        )
        await model.load()
        let staleItem = try #require(model.items.first)
        await model.consume(item: staleItem)
        await model.consume(item: staleItem)
        #expect(requests == 1)
    }

    @Test func repeatedSuccessProducesDistinctFeedback() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(
            body: #"{"powerups":{"1":2}}"#, store: store,
            consumeBody: #"{"powerups":{"1":1},"visits":[]}"#
        )
        await model.load()
        model.selectedItemID = 1
        let initial = model.activationID
        await model.consumeSelected()
        let first = model.activationID
        let firstEffect = model.mapEffect?.id
        await model.consumeSelected()
        #expect(model.mapEffect?.id != firstEffect)
        #expect(initial != first)
        #expect(first != model.activationID)
        #expect(model.selectedItem?.count == 1)
    }

    @Test func concurrentUseOnlySendsOneRequest() async throws {
        let store = try makeStore()
        try await seedStore(store)
        var requests = 0
        let model = try makeModel(
            body: #"{"powerups":{"1":2}}"#, store: store,
            consumeBody: #"{"powerups":{"1":1},"visits":[]}"#,
            onConsumeRequest: { _ in requests += 1 }
        )
        await model.load()
        model.selectedItemID = 1
        let first = Task { await model.consumeSelected() }
        let second = Task { await model.consumeSelected() }
        await first.value
        await second.value
        #expect(requests == 1)
        #expect(!model.isConsuming)
    }

    @Test func consumePicksCellsNearestTheWindowCenter() async throws {
        let grid = HexGridService()
        let origin = try #require(grid.center(of: rivalOwnedCell))
        let window = grid.cells(
            in: MKCoordinateRegion(
                center: origin, span: MKCoordinateSpan(latitudeDelta: 0.004, longitudeDelta: 0.004)
            ),
            resolution: HexGridService.baseResolution
        )
        try #require(window.count >= 4)
        let store = try makeStore()
        try await store.restore(window.map {
            HexInfo(cell: $0, totals: HexTotals(totalVisits: 3, rivalScore: 4), userVisit: nil)
        })
        var captured: URLRequest?
        let model = try makeModel(
            body: #"{"powerups":{"1":1}}"#, store: store,
            onConsumeRequest: { captured = $0 }
        )
        model.mapWindowProvider = { window }
        model.mapCenterProvider = { origin }
        await model.load()
        await model.consume(item: try #require(model.items.first))
        let expected = window
            .map { ($0, MKMapPoint(grid.center(of: $0) ?? origin).distance(to: MKMapPoint(origin))) }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.rawValue < $1.0.rawValue }
            .prefix(3)
            .map(\.0.description)
        #expect(try sentCells(captured) == expected)
    }

    @Test func selectionPreviewsTargetsAndClearsOnDeselect() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let grid = HexGridService()
        let model = try makeModel(body: #"{"powerups":{"1":1}}"#, store: store)
        await model.load()
        model.mapCenterProvider = { grid.center(of: self.rivalOwnedCell) }
        model.selectedItemID = 1
        let preview = try #require(model.mapEffect)
        #expect(preview.phase == .preview)
        #expect(preview.type == .infiltrate)
        // The cell at the provided center leads the deterministic ordering.
        #expect(preview.cells.first == rivalOwnedCell)
        #expect(Set(preview.cells) == [rivalOwnedCell, unvisitedCell])
        model.selectedItemID = nil
        #expect(model.mapEffect == nil)
    }

    @Test func previewTracksCameraMoves() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let grid = HexGridService()
        var center = try #require(grid.center(of: rivalOwnedCell))
        let model = try makeModel(body: #"{"powerups":{"1":1}}"#, store: store)
        await model.load()
        model.mapCenterProvider = { center }
        model.selectedItemID = 1
        let first = try #require(model.mapEffect)
        #expect(first.cells.first == rivalOwnedCell)

        center = try #require(grid.center(of: unvisitedCell))
        model.cameraMoved()

        let moved = try #require(model.mapEffect)
        #expect(moved.phase == .preview)
        #expect(moved.id != first.id)
        #expect(moved.cells.first == unvisitedCell)
    }

    @Test func failedConsumeRestoresPreviewWhileSelected() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(
            body: #"{"powerups":{"1":1}}"#, store: store,
            consumeStatus: 500, consumeBody: #"{"error":"Rejected"}"#
        )
        await model.load()
        model.mapCenterProvider = { HexGridService().center(of: self.rivalOwnedCell) }
        model.selectedItemID = 1
        try #require(model.mapEffect?.phase == .preview)
        await model.consumeSelected()
        #expect(model.message == "Rejected")
        #expect(model.mapEffect?.phase == .preview)
        #expect(model.mapEffect?.cells.first == rivalOwnedCell)
    }

    @Test func newAttemptReplacesOldMessageWithoutSuccessFeedbackOnFailure() async throws {
        let store = try makeStore()
        try await seedStore(store)
        var model: ManeuverInventoryViewModel?
        var messageAtRequest: String? = "Not requested"
        let inventory = try makeModel(
            body: #"{"powerups":{"1":1}}"#, store: store,
            consumeStatus: 500, consumeBody: #"{"error":"Try again later"}"#,
            onConsumeRequest: { _ in messageAtRequest = model?.message }
        )
        model = inventory
        defer { model = nil }
        await inventory.load()
        inventory.selectedItemID = 1
        inventory.mapWindowProvider = { nil }
        await inventory.consumeSelected()
        #expect(inventory.message?.contains("Zoom in") == true)
        let initial = inventory.activationID
        inventory.mapWindowProvider = { self.window }
        await inventory.consumeSelected()
        #expect(messageAtRequest == nil)
        #expect(inventory.message == "Try again later")
        #expect(inventory.activationID == initial)
        #expect(inventory.activatedItemID == nil)
        #expect(inventory.selectedItemID == 1)
    }

    @Test func serverErrorLeavesInventory() async throws {
        let store = try makeStore()
        try await seedStore(store)
        let model = try makeModel(
            body: #"{"powerups":{"1":1}}"#,
            store: store,
            consumeStatus: 400,
            consumeBody: #"{"error":"Maneuver not in inventory"}"#
        )
        await model.load()
        await model.consume(item: try #require(model.items.first))
        #expect(model.items.map(\.count) == [1])
        #expect(model.message == "Maneuver not in inventory")
        #expect(model.isConsuming == false)
    }
}
