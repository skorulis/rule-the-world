import Foundation

struct AnalyticsConfiguration: Equatable {
    let token: String
    let host: String

    init?(values: [String: Any]) {
        guard let token = values["PostHogProjectToken"] as? String,
              token.hasPrefix("phc_"), token.count > 4,
              !token.contains(where: { $0.isWhitespace }),
              let host = values["PostHogHost"] as? String,
              let url = URLComponents(string: host), url.scheme == "https",
              let hostname = url.host, !hostname.isEmpty,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path.isEmpty || url.path == "/" else { return nil }
        self.token = token
        self.host = host
    }

    static func allowsCollection(isDebug: Bool, isTesting: Bool, isPreview: Bool, endpoint: NetworkEndpoint) -> Bool {
        !isDebug && !isTesting && !isPreview && endpoint == .production
    }
}

enum AnalyticsScreen: String {
    case onboarding, login, bannerSetup = "banner_setup", locationPermission = "location_permission"
    case notificationPermission = "notification_permission", map, profile, stats, shop, inventory
    case territories = "titles", territoryRanks = "region_titles"
    case dailyQuests = "daily_quests", visitLog = "visit_log"
    case bannerEditor = "banner_editor", deleteAccount = "delete_account"
    case notificationSettings = "notification_settings", privacyPolicy = "privacy_policy"
    case settings
    case leaderboards
    case eventLog = "event_log"
}

enum AnalyticsAction: String {
    case signIn = "sign_in", signUp = "sign_up", dailyReward = "daily_reward"
    case stipend, lootBoxPurchase = "loot_box_purchase", maneuver = "power_up"
}

enum AnalyticsOutcome: String { case attempted, succeeded, failed }
enum AnalyticsProvider: String { case email, apple, google }
enum AnalyticsFailure: String {
    case authentication, network, rejected, unknown

    init(error: Error) {
        switch error {
        case AuthError.invalidCredentials, AuthError.invalidSocialCredentials: self = .authentication
        case AuthError.transport: self = .network
        case let error as URLError: self = error.code == .badServerResponse ? .rejected : .network
        default: self = .unknown
        }
    }
}

enum AnalyticsEvent {
    case foreground, background, onboardingViewed(Int), onboardingCompleted, onboardingSkipped
    case bannerSetupCompleted, signedOut
    case action(AnalyticsAction, AnalyticsOutcome, provider: AnalyticsProvider? = nil,
                itemID: Int? = nil, count: Int? = nil, coinCost: Int? = nil,
                tileCount: Int? = nil, failure: AnalyticsFailure? = nil,
                itemType: ManeuverType? = nil, rarity: Rarity? = nil)

    var name: String {
        switch self {
        case .foreground: "app_foregrounded"
        case .background: "app_backgrounded"
        case .onboardingViewed: "onboarding_page_viewed"
        case .onboardingCompleted: "onboarding_completed"
        case .onboardingSkipped: "onboarding_skipped"
        case .bannerSetupCompleted: "banner_setup_completed"
        case .signedOut: "signed_out"
        case let .action(action, outcome, _, _, _, _, _, _, _, _): "\(action.rawValue)_\(outcome.rawValue)"
        }
    }

    var properties: [String: Any] {
        switch self {
        case let .onboardingViewed(page): return ["page_index": page]
        case let .action(_, _, provider, itemID, count, coinCost, tileCount, failure, itemType, rarity):
            var result: [String: Any] = [:]
            result["provider"] = provider?.rawValue
            result["item_id"] = itemID
            result["count"] = count
            result["coin_cost"] = coinCost
            result["tile_count"] = tileCount
            result["failure_category"] = failure?.rawValue
            result["item_type"] = itemType?.rawValue
            result["rarity"] = rarity?.rawValue
            return result
        default: return [:]
        }
    }
}

@MainActor
protocol AnalyticsTransport {
    var identifiedUserID: String? { get }
    func capture(_ event: AnalyticsEvent)
    func screen(_ screen: AnalyticsScreen)
    func identify(_ userID: String)
    func reset()
}

@MainActor
final class AnalyticsService {
    private let transport: (any AnalyticsTransport)?
    private let isEnabled: () -> Bool
    private(set) var identifiedUserID: String?
    private(set) var generation = UUID()

    init(transport: (any AnalyticsTransport)? = nil, isEnabled: @escaping () -> Bool = { true }) {
        self.transport = transport
        self.identifiedUserID = transport?.identifiedUserID
        self.isEnabled = isEnabled
    }

    var isCollecting: Bool { transport != nil && isEnabled() }

    func capture(_ event: AnalyticsEvent, generation: UUID? = nil) {
        guard isEnabled(), generation == nil || generation == self.generation else { return }
        transport?.capture(event)
    }

    func screen(_ screen: AnalyticsScreen) {
        guard isEnabled() else { return }
        transport?.screen(screen)
    }

    func identify(_ userID: String?) {
        guard isEnabled(), let userID, !userID.isEmpty, userID != identifiedUserID else { return }
        if identifiedUserID != nil { reset() }
        transport?.identify(userID)
        identifiedUserID = userID
    }

    func reset() {
        generation = UUID()
        identifiedUserID = nil
        transport?.reset()
    }
}
