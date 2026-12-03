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

    @Test func decodesAuthActions() throws {
        let signUp = "{\"type\":\"auth\",\"action\":\"sign_up\"}"
            .replacingOccurrences(of: "\"", with: "\\\"")
        let signIn = "{\"type\":\"auth\",\"action\":\"sign_in\"}"
            .replacingOccurrences(of: "\"", with: "\\\"")
        let events = try decode("""
            {"events":[
                {"id":1,"at":"2026-11-25T00:00:00Z","message":"\(signIn)"},
                {"id":2,"at":"2026-11-25T00:00:00Z","message":"\(signUp)"}
            ]}
            """)
        #expect(events.map(\.payload) == [.auth(action: .signIn), .auth(action: .signUp)])
    }

    @Test func decodesAStipendPayload() throws {
        let message = "{\"type\":\"stipend\",\"amount\":250}"
            .replacingOccurrences(of: "\"", with: "\\\"")
        let events = try decode("""
            {"events":[{"id":9,"at":"2026-11-25T08:00:00Z","message":"\(message)"}]}
            """)
        #expect(events.first?.payload == .stipend(amount: 250))
    }

    @Test func fallsBackForUnknownOrInvalidMessages() throws {
        let sideways = "{\"type\":\"rank_change\",\"direction\":\"sideways\",\"rank\":1,"
            + "\"regionType\":\"state\",\"region\":2}"
            .replacingOccurrences(of: "\"", with: "\\\"")
        let badAction = "{\"type\":\"auth\",\"action\":\"sign_out\"}"
            .replacingOccurrences(of: "\"", with: "\\\"")
        let events = try decode("""
            {"events":[
                {"id":1,"at":"2026-11-25T00:00:00Z","message":"not json"},
                {"id":2,"at":"2026-11-25T00:00:00Z","message":"{\\"type\\":\\"quest_done\\",\\"quest\\":4}"},
                {"id":3,"at":"2026-11-25T00:00:00Z","message":"\(badAction)"},
                {"id":4,"at":"2026-11-25T00:00:00Z","message":"\(sideways)"}
            ]}
            """)
        #expect(events.map(\.payload) == [.unknown, .unknown, .unknown, .unknown])
        #expect(events.first?.message == "not json")
    }
}
