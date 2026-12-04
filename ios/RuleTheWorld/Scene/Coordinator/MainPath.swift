import ASKCoordinator
import Foundation

enum MainPath: CoordinatorPath {
    case signedOut
    case hexMap
    case visitLog
    case profile
    case stats
    case leaderboards
    case eventLog
    case deleteAccount
    case bannerEditor(String)
    case maneuverInventory(ManeuverInventoryViewModel)
    case territories
    case territoryRanks(TerritoriesViewModel.Item)
    case shop
    case dailyQuests
    case privacyPolicy
    case notificationSettings
    case settings
    case notification(AppNotification, UUID)

    var id: String {
        switch self {
        case .signedOut:
            "signedOut"
        case .hexMap:
            "hexMap"
        case .visitLog:
            "visitLog"
        case .profile:
            "profile"
        case .stats:
            "stats"
        case .leaderboards:
            "leaderboards"
        case .eventLog:
            "eventLog"
        case .deleteAccount:
            "deleteAccount"
        case let .bannerEditor(userID):
            "bannerEditor:\(userID)"
        case .maneuverInventory:
            "maneuverInventory"
        case .territories:
            "territories"
        case let .territoryRanks(item):
            "territoryRanks:\(item.id)"
        case .dailyQuests:
            "dailyQuests"
        case .privacyPolicy:
            "privacyPolicy"
        case .notificationSettings:
            "notificationSettings"
        case .settings:
            "settings"
        case .shop:
            "shop"
        case let .notification(notification, sessionID):
            "notification:\(sessionID):\(notification.id)"
        }
    }
}
