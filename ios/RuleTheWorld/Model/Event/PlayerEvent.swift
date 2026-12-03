import Foundation

nonisolated struct PlayerEvent: Decodable, Identifiable, Sendable {
    let id: Int
    let createdAt: Date?
    let message: String
    let payload: Payload

    enum Payload: Equatable, Sendable {
        case rankChange(direction: Direction, rank: Int, regionType: String, region: Int64)
        case unknown
    }

    enum Direction: String, Sendable {
        case gained, lost
    }

    private enum CodingKeys: String, CodingKey {
        case id, at, message
    }

    init(id: Int, createdAt: Date?, message: String) {
        self.id = id
        self.createdAt = createdAt
        self.message = message
        self.payload = Self.decodePayload(message)
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(Int.self, forKey: .id)
        let message = try container.decode(String.self, forKey: .message)
        let at = try? container.decode(String.self, forKey: .at)
        self.init(
            id: id,
            createdAt: at.flatMap(Self.parseDate),
            message: message
        )
    }

    private static func parseDate(_ value: String) -> Date? {
        (try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(value, strategy: Date.ISO8601FormatStyle()))
    }

    private struct RankChangeMessage: Decodable {
        let direction: String
        let rank: Int
        let regionType: String
        let region: Int64
    }

    private static func decodePayload(_ message: String) -> Payload {
        guard let data = message.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.type == "rank_change",
              let change = try? JSONDecoder().decode(RankChangeMessage.self, from: data),
              let direction = Direction(rawValue: change.direction),
              change.rank > 0, change.region > 0 else { return .unknown }
        return .rankChange(
            direction: direction,
            rank: change.rank,
            regionType: change.regionType,
            region: change.region
        )
    }

    private struct Envelope: Decodable {
        let type: String
    }
}
