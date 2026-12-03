import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct ConsumeManeuverRequestTests {
    private let cells = [HexCell(rawValue: 0x8a2830828767fff), HexCell(rawValue: 0x8a2830828760fff)]

    private func service(status: Int = 200, body: String, onRequest: @escaping (URLRequest) -> Void = { _ in }) -> AuthenticatedService {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("session-token")
        return AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            onRequest(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        })
    }

    @Test func postsManeuverIdAndCells() async throws {
        var captured: URLRequest?
        _ = try await service(body: #"{"powerups":{},"visits":[]}"#, onRequest: { captured = $0 })
            .consumeManeuver(id: 2, cells: cells)
        let request = try #require(captured)
        #expect(request.url?.path == "/api/powerup/consume")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer session-token")
        let payload = try #require(request.httpBody)
        let body = try JSONSerialization.jsonObject(with: payload) as? [String: Any]
        #expect(body?["powerup"] as? Int == 2)
        #expect(body?["cells"] as? [String] == ["8a2830828767fff", "8a2830828760fff"])
    }

    @Test func decodesInventoryAndChangedHexes() async throws {
        let response = try await service(body: """
            {"powerups":{"1":2},"visits":[{"totals":{"totalVisits":4,"rivalScore":1.5},"userVisit":{"cell":"8a2830828767fff","lastVisit":"2026-11-20T10:00:00Z","score":6,"lastScore":0.5,"total":2}}]}
            """).consumeManeuver(id: 1, cells: cells)
        #expect(response.powerups == ["1": 2])
        let info = try #require(response.visits.first)
        #expect(info.cell == HexCell(rawValue: 0x8a2830828767fff))
        #expect(info.totals == HexTotals(totalVisits: 4, rivalScore: 1.5))
        #expect(info.userVisit?.score == 6)
    }

    @Test func sendsBattleDiagnosticAndDecodesLossWithoutAttackerVisit() async throws {
        var captured: URLRequest?
        let response = try await service(body: #"""
            {"powerups":{},"visits":[{"cell":"8a2830828767fff",
            "totals":{"totalVisits":2,"rivalScore":1},"userVisit":null}],
            "battle":{"outcome":"failure","cell":"8a2830828767fff","probabilityBasisPoints":8571,"formulaVersion":1}}
            """#, onRequest: { captured = $0 })
            .consumeManeuver(id: 10, cells: [cells[0]], battle: BattleDiagnostics(probabilityBasisPoints: 8571))
        let body = try JSONSerialization.jsonObject(with: #require(captured?.httpBody)) as? [String: Any]
        let battle = try #require(body?["battle"] as? [String: Int])
        #expect(battle == ["probabilityBasisPoints": 8571, "formulaVersion": 1])
        #expect(response.battle?.outcome == .failure)
        #expect(response.visits.first?.cell == cells[0])
        #expect(response.visits.first?.userVisit == nil)
    }

    @Test func rejectsFailedResponses() async {
        await #expect(throws: (any Error).self) {
            _ = try await service(status: 500, body: "{}").consumeManeuver(id: 1, cells: cells)
        }
    }
}
