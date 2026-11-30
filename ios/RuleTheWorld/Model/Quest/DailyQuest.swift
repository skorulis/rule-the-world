import Foundation

nonisolated enum DailyQuestType: String, Decodable, Sendable {
    case visitTiles = "visit_tiles"
    case visitNewTiles = "visit_new_tiles"
}

nonisolated struct DailyQuest: Decodable, Sendable, Identifiable {
    let id: String
    let catalogId: Int
    let type: DailyQuestType
    let rarity: Rarity
    let value: Int
    let coinReward: Int
    let progress: Int
    let completed: Bool
    let claimed: Bool

    var title: String {
        let noun = value == 1 ? "tile" : "tiles"
        return "Visit \(value.formatted()) \(type == .visitNewTiles ? "new " : "")\(noun)"
    }

    var displayedProgress: Int { min(max(progress, 0), max(value, 0)) }
    var fraction: Double { value > 0 ? Double(displayedProgress) / Double(value) : 0 }
}

nonisolated struct TodayResponse: Decodable, Sendable {
    let day: String
    let serverNow: Date
    let resetsAt: Date
    let quests: [DailyQuest]

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let value = try decoder.singleValueContainer().decode(String.self)
            if let date = try? Date(value, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
                return date
            }
            return try Date(value, strategy: Date.ISO8601FormatStyle())
        }
        return decoder
    }
}

nonisolated struct QuestClaimResponse: Decodable, Sendable {
    let credited: Int
    let coins: Int
    let totalEarnings: Int
    let today: TodayResponse
}

nonisolated struct QuestRequestFailure: Decodable, Error {
    let error: String
}
