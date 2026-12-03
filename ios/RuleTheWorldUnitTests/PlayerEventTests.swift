import Foundation
import Testing
@testable import RuleTheWorld

struct PlayerEventTests {
    private func decode(_ json: String) throws -> [PlayerEvent] {
        try JSONDecoder().decode(EventLogResponse.self, from: Data(json.utf8)).events
    }

    private func rankChangeJSON(
        id: Int, direction: String, rank: Int, regionType: String, region: Int64
    ) -> String {
        let message = "{\"type\":\"rank_change\",\"direction\":\"\(direction)\",\"rank\":\(rank),"
            + "\"regionType\":\"\(regionType)\",\"region\":\(region)}"
            .replacingOccurrences(of: "\"", with: "\\\"")
        return #"{"events":[{"id":\#(id),"at":"2026-11-25T12:34:56.000Z","message":"\#(message)"}]}"#
    }

    @Test func decodesARankChangePayload() throws {
        let events = try decode(rankChangeJSON(id: 7, direction: "gained", rank: 12,
                                               regionType: "state", region: 1159313263))
        #expect(events.count == 1)
        let event = try #require(events.first)
        #expect(event.id == 7)
        #expect(event.createdAt != nil)
        #expect(event.payload == .rankChange(direction: .gained, rank: 12,
                                             regionType: "state", region: 1159313263))
    }

    @Test func decodesALostDirection() throws {
        let events = try decode(rankChangeJSON(id: 3, direction: "lost", rank: 5,
                                               regionType: "global", region: 1))
        #expect(events.first?.payload == .rankChange(direction: .lost, rank: 5,
                                                     regionType: "global", region: 1))
    }

    @Test func fallsBackForUnknownOrInvalidMessages() throws {
        let sideways = "{\"type\":\"rank_change\",\"direction\":\"sideways\",\"rank\":1,"
            + "\"regionType\":\"state\",\"region\":2}"
            .replacingOccurrences(of: "\"", with: "\\\"")
        let events = try decode("""
            {"events":[
                {"id":1,"at":"2026-11-25T00:00:00Z","message":"not json"},
                {"id":2,"at":"2026-11-25T00:00:00Z","message":"{\\"type\\":\\"quest_done\\",\\"quest\\":4}"},
                {"id":4,"at":"2026-11-25T00:00:00Z","message":"\(sideways)"}
            ]}
            """)
        #expect(events.map(\.payload) == [.unknown, .unknown, .unknown])
        #expect(events.first?.message == "not json")
    }
}
