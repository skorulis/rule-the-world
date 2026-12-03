import Foundation
import Testing
@testable import RuleTheWorld

struct HexVisitCodableTests {
    private func payload(
        date: String = "2026-11-20T10:00:00Z",
        score: Double = 12.5, lastScore: Double = 0.5, total: Int = 42
    ) -> Data {
        Data("""
            {"lastVisit":"\(date)","score":\(score),"lastScore":\(lastScore),"total":\(total)}
            """.utf8)
    }

    @Test func decodesISO8601DatesWithAndWithoutFractionalSeconds() throws {
        for (date, fraction) in [
            ("2026-11-20T10:00:00Z", 0.0),
            ("2026-11-20T12:00:00+02:00", 0.0),
            ("2026-11-20T10:00:00.125Z", 0.125),
            ("2026-11-20T12:00:00.125+02:00", 0.125),
        ] {
            let visit = try JSONDecoder().decode(HexVisit.self, from: payload(date: date))
            let expected = try #require(ISO8601DateFormatter().date(from: "2026-11-20T10:00:00Z"))
            #expect(abs(visit.lastVisit.timeIntervalSince(expected) - fraction) < 0.000_001)
            #expect(visit.score == 12.5)
            #expect(visit.lastScore == 0.5)
            #expect(visit.total == 42)
        }
    }

    @Test func encodesWireFormatAndRoundTrips() throws {
        let original = try JSONDecoder().decode(
            HexVisit.self, from: payload(date: "2026-11-20T10:00:00.125Z")
        )
        let data = try JSONEncoder().encode(original)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["lastVisit"] as? String == "2026-11-20T10:00:00.125Z")
        #expect(try JSONDecoder().decode(HexVisit.self, from: data) == original)
    }

    @Test func encodesWholeSecondsWithFractionalWireFormat() throws {
        let visit = try JSONDecoder().decode(HexVisit.self, from: payload())
        let data = try JSONEncoder().encode(visit)
        let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["lastVisit"] as? String == "2026-11-20T10:00:00.000Z")
        #expect(try JSONDecoder().decode(HexVisit.self, from: data) == visit)
    }

    @Test func concurrentlyRoundTripsBothDateFormats() async throws {
        let inputs = [payload(), payload(date: "2026-11-20T12:00:00.125+02:00")]
        let expected = try inputs.map { try JSONDecoder().decode(HexVisit.self, from: $0) }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<64 {
                let input = inputs[index % inputs.count]
                let original = expected[index % expected.count]
                group.addTask {
                    let visit = try JSONDecoder().decode(HexVisit.self, from: input)
                    #expect(visit == original)
                    let data = try JSONEncoder().encode(visit)
                    #expect(try JSONDecoder().decode(HexVisit.self, from: data) == original)
                }
            }
            try await group.waitForAll()
        }
    }

    @Test func legacyScoresDefaultToZeroPenaltyAndNewScoresRoundTrip() throws {
        var visit = try JSONDecoder().decode(HexVisit.self, from: payload())
        #expect(visit.battlePenalty == 0)
        visit.battlePenalty = 9.75
        let encoded = try JSONEncoder().encode(visit)
        #expect(try JSONDecoder().decode(HexVisit.self, from: encoded) == visit)
        let nextVisit = visit.recordingVisit(score: 1, at: visit.lastVisit.addingTimeInterval(86_400))
        #expect(nextVisit.battlePenalty == 9.75)
    }

    @Test func negativeBattlePenaltyFailsDecoding() {
        let data = Data(#"{"lastVisit":"2026-11-20T10:00:00Z","score":1,"lastScore":0,"total":1,"battlePenalty":-1}"#.utf8)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(HexVisit.self, from: data)
        }
    }

    @Test func rejectsInvalidWireValues() {
        for data in [
            payload(date: "invalid"),
            payload(score: -1), payload(lastScore: -0.1), payload(lastScore: 1.1), payload(total: -1),
        ] {
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(HexVisit.self, from: data)
            }
        }
    }
}
