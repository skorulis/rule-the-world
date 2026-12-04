import Foundation

nonisolated struct GlobalLeaderboards: Decodable, Sendable {
    let troops: Board
    let coinsEarned: Board

    struct Board: Decodable, Sendable {
        let leaders: [Entry]
        let currentPlayer: Entry?
    }

    struct Entry: Decodable, Identifiable, Sendable {
        let userId: String
        let name: String
        let rank: Int
        let value: Double

        var id: String { userId }
        var formattedValue: String { value.rounded(.down).formatted() }
    }
}

nonisolated enum LeaderboardMetric: String, CaseIterable, Sendable {
    case troops
    case coinsEarned

    var title: String {
        switch self {
        case .troops: "Troops"
        case .coinsEarned: "Coins earned"
        }
    }
}
