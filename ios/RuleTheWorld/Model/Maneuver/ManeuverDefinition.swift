import Foundation

nonisolated enum ManeuverType: String, Decodable, Sendable {
    case infiltrate
    case defend
    case explore
    case attack

    var displayName: String {
        rawValue.prefix(1).uppercased() + rawValue.dropFirst()
    }
}

nonisolated struct ManeuverDefinition: Decodable, Sendable, Identifiable {
    let id: Int
    let type: ManeuverType
    let rarity: Rarity
    let bonus: Int
    var battleStrength: Int?
    let squares: Int
    let description: String

    var displayName: String {
        "\(rarity.displayName) \(type.displayName)"
    }

    var formattedDescription: String {
        description
            .replacingOccurrences(of: "{bonus}", with: String(bonus))
            .replacingOccurrences(of: "{squares}", with: String(squares))
    }
}
