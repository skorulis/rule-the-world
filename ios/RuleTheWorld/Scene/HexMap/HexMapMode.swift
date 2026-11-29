import SwiftUI

enum HexMapMode: String, CaseIterable, Identifiable {
    case territory
    case exploration

    var id: Self { self }

    var title: String {
        switch self {
        case .territory:
            return "Territory"
        case .exploration:
            return "Exploration"
        }
    }

    var systemImage: String {
        switch self {
        case .territory:
            return "flag.fill"
        case .exploration:
            return "figure.walk"
        }
    }

    var badgeColor: Color {
        switch self {
        case .territory:
            return .hexOwned
        case .exploration:
            return .hexVisited
        }
    }
}
