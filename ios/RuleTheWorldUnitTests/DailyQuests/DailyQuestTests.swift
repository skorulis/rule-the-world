import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct DailyQuestTests {
    static func todayBody(day: String = "2026-11-30", progress: Int = 5, claimed: Bool = false) -> String {
        """
        {"day":"\(day)","serverNow":"\(day)T12:00:00.000Z","resetsAt":"2026-12-01T00:00:00.000Z",
        "quests":[{"id":"\(day)/common","catalogId":1,"type":"visit_tiles","rarity":"common",
        "value":5,"coinReward":25,"progress":\(progress),"completed":\(progress >= 5),"claimed":\(claimed)}]}
        """
    }

    @Test func decodesAndFormatsProgressAndObjectives() throws {
        let today = try TodayResponse.decoder().decode(
            TodayResponse.self, from: Data(Self.todayBody(progress: 10).utf8)
        )
        let quest = try #require(today.quests.first)
        #expect(quest.title == "Visit 5 tiles")
        #expect(quest.displayedProgress == 5)
        #expect(quest.fraction == 1)
        #expect(today.resetsAt > today.serverNow)
        let newTile = DailyQuest(id: "new", catalogId: 4, type: .visitNewTiles, rarity: .common,
                                 value: 1, coinReward: 25, progress: -1, completed: false, claimed: false)
        #expect(newTile.title == "Visit 1 new tile")
        #expect(newTile.displayedProgress == 0)
        #expect(newTile.fraction == 0)
    }

    @Test func requestsUseExpectedPathsAndClaimSelectionOnly() throws {
        let request = ClaimQuestRequest(day: "2026-11-30", questId: "2026-11-30/common")
        #expect(TodayRequest().endpoint == "api/today")
        #expect(TodayRequest().method == "GET")
        #expect(request.endpoint == "api/quests/claim")
        #expect(request.method == "POST")
        let body = try #require(request.body)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: String])
        #expect(json == ["day": "2026-11-30", "questId": "2026-11-30/common"])
        let response = HTTPURLResponse(url: URL(string: "http://test/api/quests/claim")!,
                                       statusCode: 409, httpVersion: nil, headerFields: nil)!
        #expect(throws: QuestRequestFailure.self) {
            try request.decode(data: Data(#"{"error":"This quest has expired"}"#.utf8), response: response)
        }
    }

    @Test func authenticatedTodayRequestUsesBearerToken() async throws {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("test-token")
        let service = AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            #expect(request.url?.path == "/api/today")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token")
            return (Data(Self.todayBody().utf8), HTTPURLResponse(url: request.url!, statusCode: 200,
                                                                httpVersion: nil, headerFields: nil)!)
        })
        #expect(try await service.fetchToday().quests.count == 1)
    }
}
