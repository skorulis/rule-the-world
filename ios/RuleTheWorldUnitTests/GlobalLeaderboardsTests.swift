import Foundation
import Testing
@testable import RuleTheWorld

struct GlobalLeaderboardsTests {
    static let json = """
        {"troops":{"leaders":[
          {"userId":"a","name":"Alex","rank":1,"value":275.5},
          {"userId":"b","name":"Sam","rank":1,"value":275.5}],
          "currentPlayer":{"userId":"me","name":"Me","rank":70,"value":0}},
        "coinsEarned":{"leaders":[],"currentPlayer":null}}
        """

    @Test func decodesBothBoardsAndFractionalTotals() throws {
        let boards = try JSONDecoder().decode(GlobalLeaderboards.self, from: Data(Self.json.utf8))
        #expect(boards.troops.leaders.map(\.rank) == [1, 1])
        #expect(boards.troops.leaders.first?.value == 275.5)
        #expect(boards.troops.leaders.first?.id == "a")
        #expect(boards.troops.currentPlayer?.value == 0)
        #expect(boards.coinsEarned.leaders.isEmpty)
        #expect(boards.coinsEarned.currentPlayer == nil)
    }

    @Test func requestUsesReadOnlyEndpointAndDecodesSuccess() throws {
        let request = LeaderboardsRequest()
        #expect(request.endpoint == "api/leaderboards")
        #expect(request.method == "GET")
        #expect(request.body == nil)
        let url = URL(string: "https://example.com/api/leaderboards")!
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        let boards = try request.decode(data: Data(Self.json.utf8), response: response)
        #expect(boards.troops.currentPlayer?.rank == 70)
    }

    @Test func rejectsUnsuccessfulResponses() {
        let url = URL(string: "https://example.com/api/leaderboards")!
        for status in [401, 500] {
            let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
            #expect(throws: URLError.self) {
                try LeaderboardsRequest().decode(data: Data(Self.json.utf8), response: response)
            }
        }
    }
}
