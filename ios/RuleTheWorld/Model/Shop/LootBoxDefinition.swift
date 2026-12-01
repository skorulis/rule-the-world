import Foundation

nonisolated struct LootBoxDefinition: Decodable, Sendable, Identifiable {
    let id: Int
    let name: String
    let cost: Int
    let rarity: Rarity
    let rewardCount: Int
    let odds: [Rarity: Double]

    private enum CodingKeys: String, CodingKey {
        case id, name, cost, rarity, rewardCount, odds
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        cost = try container.decode(Int.self, forKey: .cost)
        rarity = try container.decode(Rarity.self, forKey: .rarity)
        rewardCount = try container.decode(Int.self, forKey: .rewardCount)
        odds = try container.decode([String: Double].self, forKey: .odds)
            .reduce(into: [:]) { result, pair in
                guard let key = Rarity(rawValue: pair.key) else {
                    throw DecodingError.dataCorruptedError(
                        forKey: .odds, in: container,
                        debugDescription: "Unknown rarity '\(pair.key)'")
                }
                result[key] = pair.value
            }
    }

    var imageName: String {
        switch rarity {
        case .common: "ChestCommon"
        case .rare: "ChestRare"
        case .epic: "ChestEpic"
        case .legendary, .mythic: "ChestEpic"
        }
    }

    var openImageName: String {
        switch rarity {
        case .common: "ChestCommonOpen"
        case .rare: "ChestRareOpen"
        case .epic, .legendary, .mythic: "ChestEpicOpen"
        }
    }

    var oddsSummary: String {
        odds.sorted { $0.key < $1.key }
            .map { "\($0.key.displayName) \(Int(($0.value * 100).rounded()))%" }
            .joined(separator: "\n")
    }
}
