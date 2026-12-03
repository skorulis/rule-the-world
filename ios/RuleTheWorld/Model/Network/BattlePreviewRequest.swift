import ASKCore
import Foundation

nonisolated struct BattlePreview: Decodable, Sendable {
    let cell: HexCell
    let eligible: Bool
    let formulaVersion: Int
    let inputs: BattleInputs

    private enum CodingKeys: String, CodingKey {
        case cell, eligible, formulaVersion
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decode(String.self, forKey: .cell)
        guard let value = UInt64(raw, radix: 16) else { throw URLError(.cannotParseResponse) }
        cell = HexCell(rawValue: value)
        eligible = try container.decode(Bool.self, forKey: .eligible)
        formulaVersion = try container.decode(Int.self, forKey: .formulaVersion)
        inputs = try BattleInputs(from: decoder)
    }
}

struct BattlePreviewRequest: HTTPRequest {
    typealias ResponseType = BattlePreview

    let endpoint = "api/powerup/battle-preview"
    let method = "GET"
    let params: [String: String]
    let body: Data? = nil
    let headers: [String: String] = [:]

    init(cell: HexCell) {
        params = ["cell": cell.description]
    }

    func decode(data: Data, response: URLResponse) throws -> BattlePreview {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(BattlePreview.self, from: data)
    }
}
