import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct EventLogViewModelTests {
    private func makeModel(
        handler: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse)
    ) throws -> (EventLogViewModel, AppDatabase) {
        let database = try AppDatabase.inMemory()
        let tokenStore = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokenStore.save("session-token")
        let service = AuthenticatedService(tokenStore: tokenStore,
                                           urlSession: FakeURLSession(handler: handler))
        let catalog = RankCatalog(data: Data("""
            {"state":[{"number":12,"name":"Duke","rarity":"epic","description":"A state rank"}],
             "global":[{"number":1,"name":"Emperor","rarity":"legendary","description":"A global rank"}]}
            """.utf8))
        let regionNames = RegionNameCatalog(data: Data(#"{"1159313263":"Victoria"}"#.utf8))
        return (EventLogViewModel(service: service, session: database.session,
                                catalog: catalog, regionNames: regionNames), database)
    }

    private static func ok(_ request: URLRequest, _ json: String) -> (Data, URLResponse) {
        (Data(json.utf8),
         HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }

    private static func message(direction: String, rank: Int, regionType: String, region: Int64) -> String {
        "{\"type\":\"rank_change\",\"direction\":\"\(direction)\",\"rank\":\(rank),"
            + "\"regionType\":\"\(regionType)\",\"region\":\(region)}"
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    @Test func loadsAndFormatsEventsFromTheEndpoint() async throws {
        let (model, _) = try makeModel { request in
            #expect(request.url?.path == "/api/me/events")
            return Self.ok(request, """
                {"events":[
                    {"id":2,"at":"2026-11-25T12:00:00.000Z",
                    "message":"\(Self.message(direction: "gained", rank: 12,
                                            regionType: "state", region: 1159313263))"},
                    {"id":1,"at":"2026-11-24T12:00:00.000Z",
                    "message":"\(Self.message(direction: "lost", rank: 1,
                                            regionType: "global", region: 1))"}
                ]}
                """)
        }
        await model.load()
        #expect(model.hasLoaded)
        #expect(model.message == nil)
        #expect(model.items.map(\.id) == [2, 1])
        #expect(model.items.first?.text == "You have gained the rank of Duke in Victoria")
        #expect(model.items.first?.icon == nil)
        #expect(model.items.last?.text == "You have lost the rank of Emperor in the World")
    }

    @Test func formatsAuthEvents() async throws {
        let (model, _) = try makeModel { request in
            Self.ok(request, """
                {"events":[
                    {"id":2,"at":"2026-11-25T12:00:00.000Z",
                    "message":"{\\"type\\":\\"auth\\",\\"action\\":\\"sign_in\\"}"},
                    {"id":1,"at":"2026-11-24T12:00:00.000Z",
                    "message":"{\\"type\\":\\"auth\\",\\"action\\":\\"sign_up\\"}"}
                ]}
                """)
        }
        await model.load()
        #expect(model.items.map(\.text) == ["You logged in", "You signed up"])
        #expect(model.items.first?.systemIcon != nil)
    }

    @Test func groupsItemsIntoDaySections() async throws {
        let (model, _) = try makeModel { request in
            Self.ok(request, """
                {"events":[
                    {"id":3,"at":"2026-11-25T13:00:00.000Z","message":"third"},
                    {"id":2,"at":"2026-11-25T12:00:00.000Z","message":"second"},
                    {"id":1,"at":"2026-11-24T12:00:00.000Z","message":"first"}
                ]}
                """)
        }
        await model.load()
        // 12:00 UTC on consecutive days is always a different local day
        // regardless of the time zone the test runs in.
        #expect(model.sections.count == 2)
        #expect(model.sections[0].items.map(\.id) == [3, 2])
        #expect(model.sections[1].items.map(\.id) == [1])
        #expect(model.sections.allSatisfy { $0.date != nil })
        #expect(model.sections[0].date! > model.sections[1].date!)
    }

    @Test func fallsBackToRawMessageForUnknownPayloads() async throws {
        let (model, _) = try makeModel { request in
            Self.ok(request, #"{"events":[{"id":5,"at":"2026-11-25T12:00:00.000Z","message":"Something happened"}]}"#)
        }
        await model.load()
        #expect(model.items.first?.text == "Something happened")
    }

    @Test func failedLoadShowsRetryMessage() async throws {
        let (model, _) = try makeModel { _ in throw URLError(.notConnectedToInternet) }
        await model.load()
        #expect(model.items.isEmpty)
        #expect(model.message != nil)
        #expect(model.hasLoaded)
    }

    @Test func invalidatedSessionDoesNotPublishData() async throws {
        let (model, database) = try makeModel { request in
            Self.ok(request, #"{"events":[{"id":1,"at":"2026-11-25T12:00:00.000Z","message":"hi"}]}"#)
        }
        let session = database.session
        let task = Task {
            let fetch = Task { await model.load() }
            session.invalidate()
            await fetch.value
        }
        await task.value
        #expect(model.items.isEmpty)
    }
}
