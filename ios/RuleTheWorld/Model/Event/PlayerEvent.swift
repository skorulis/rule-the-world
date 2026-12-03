import Foundation

nonisolated struct PlayerEvent: Decodable, Identifiable, Sendable {
    let id: Int
    let createdAt: Date?
    let message: String
    let payload: Payload

    enum Payload: Equatable, Sendable {
        case rankChange(direction: Direction, rank: Int, regionType: String, region: Int64)
        case auth(action: AuthAction)
        case stipend(amount: Int)
        case unknown
    }

    enum Direction: String, Sendable {
        case gained, lost
    }

    enum AuthAction: String, Sendable {
        case signUp = "sign_up"
        case signIn = "sign_in"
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

    private struct AuthMessage: Decodable {
        let action: String
    }

    private struct StipendMessage: Decodable {
        let amount: Int
    }

    private static func decodePayload(_ message: String) -> Payload {
        guard let data = message.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else {
            return .unknown
        }
        switch envelope.type {
        case "rank_change":
            guard let change = try? JSONDecoder().decode(RankChangeMessage.self, from: data),
                  let direction = Direction(rawValue: change.direction),
                  change.rank > 0, change.region > 0 else { return .unknown }
            return .rankChange(
                direction: direction,
                rank: change.rank,
                regionType: change.regionType,
                region: change.region
            )
        case "auth":
            guard let auth = try? JSONDecoder().decode(AuthMessage.self, from: data),
                  let action = AuthAction(rawValue: auth.action) else { return .unknown }
            return .auth(action: action)
        case "stipend":
            guard let stipend = try? JSONDecoder().decode(StipendMessage.self, from: data),
                  stipend.amount > 0 else { return .unknown }
            return .stipend(amount: stipend.amount)
        default:
            return .unknown
        }
    }

    private struct Envelope: Decodable {
        let type: String
    }
}
