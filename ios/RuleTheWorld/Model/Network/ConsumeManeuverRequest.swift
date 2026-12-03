import ASKCore
import Foundation

nonisolated private struct ConsumeManeuverBody: Encodable {
    let powerup: Int
    let cells: [String]
    let battle: BattleDiagnostics?
}

struct ConsumeManeuverRequest: HTTPRequest {
    typealias ResponseType = ConsumeManeuverResponse

    let endpoint = "api/powerup/consume"
    let method = "POST"
    let params: [String: String] = [:]
    let headers = ["Content-Type": "application/json"]
    let body: Data?

    init(maneuver id: Int, cells: [HexCell], battle: BattleDiagnostics? = nil) throws {
        body = try JSONEncoder().encode(ConsumeManeuverBody(
            powerup: id,
            cells: cells.map(\.description),
            battle: battle
        ))
    }

    func decode(data: Data, response: URLResponse) throws -> ConsumeManeuverResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            if let error = try? JSONDecoder().decode(ConsumeManeuverFailure.self, from: data) {
                throw error
            }
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(ConsumeManeuverResponse.self, from: data)
    }
}

nonisolated struct ConsumeManeuverFailure: Decodable, LocalizedError, Sendable {
    let error: String

    var errorDescription: String? { error }
}

nonisolated struct ConsumeManeuverResponse: Decodable, Sendable {
    let powerups: [String: Int]
    let visits: [HexInfo]
    var battle: BattleResult?
}

nonisolated struct BattleResult: Decodable, Sendable {
    enum Outcome: String, Decodable, Equatable, Sendable {
        case success
        case failure
    }

    let outcome: Outcome
    let cell: String
    let probabilityBasisPoints: Int
    let formulaVersion: Int
}
