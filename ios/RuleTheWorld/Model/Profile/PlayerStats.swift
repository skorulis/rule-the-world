import Foundation

nonisolated struct PlayerStats: Decodable, Sendable {
    let troops: Double?
    let totalTroops: Double?
    let daysPlayed: Int?
    let totalVisits: Int?
    let coinsEarned: Int?
    let stipendCoinsEarned: Int?
    let boxesPurchased: Int?
    let memberSince: Date?
    let currentStreak: Int?
    let regionsVisited: Regions
    let totalPlayers: Int?
    let totalTilesVisited: Int?

    struct Regions: Decodable, Sendable {
        let suburb: Int
        let state: Int
        let country: Int
    }

    private enum CodingKeys: String, CodingKey {
        case player, game
    }

    private enum PlayerKeys: String, CodingKey {
        case troops, daysPlayed, totalVisits, coinsEarned, stipendCoinsEarned, boxesPurchased
        case memberSince, currentStreak, regionsVisited
    }

    private enum GameKeys: String, CodingKey {
        case totalPlayers, totalTilesVisited, totalTroops
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let player = try? container.nestedContainer(keyedBy: PlayerKeys.self, forKey: .player)
        troops = ((try? player?.decode(Double.self, forKey: .troops)) ?? nil)
            .flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        daysPlayed = Self.nonNegative(player, .daysPlayed)
        totalVisits = Self.nonNegative(player, .totalVisits)
        coinsEarned = Self.nonNegative(player, .coinsEarned)
        stipendCoinsEarned = Self.nonNegative(player, .stipendCoinsEarned)
        boxesPurchased = Self.nonNegative(player, .boxesPurchased)
        memberSince = (try? player?.decode(String.self, forKey: .memberSince))?.flatMap(Self.parseDate)
        currentStreak = Self.nonNegative(player, .currentStreak)
        let regions = (try? player?.decode(Regions.self, forKey: .regionsVisited)) ?? nil
        regionsVisited = regions.flatMap { value in
            value.suburb >= 0 && value.state >= 0 && value.country >= 0 ? value : nil
        } ?? Regions(suburb: 0, state: 0, country: 0)
        let game = try? container.nestedContainer(keyedBy: GameKeys.self, forKey: .game)
        totalTroops = ((try? game?.decode(Double.self, forKey: .totalTroops)) ?? nil)
            .flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        totalPlayers = Self.nonNegative(game, .totalPlayers)
        totalTilesVisited = Self.nonNegative(game, .totalTilesVisited)
    }

    private static func nonNegative<Key: CodingKey>(
        _ container: KeyedDecodingContainer<Key>?, _ key: Key
    ) -> Int? {
        ((try? container?.decode(Int.self, forKey: key)) ?? nil).flatMap { $0 >= 0 ? $0 : nil }
    }

    private static func parseDate(_ value: String) -> Date? {
        (try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(value, strategy: Date.ISO8601FormatStyle()))
    }
}
