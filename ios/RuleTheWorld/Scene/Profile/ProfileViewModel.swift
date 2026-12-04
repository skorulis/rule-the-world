import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class ProfileViewModel {
    let tutorialQuests: TutorialQuestService
    private let authManager: AuthManager
    private let profileService: ProfileService
    private let bannerStore: BannerStore
    private(set) var banner: BannerConfiguration = .default
    private(set) var userID: String?
    var canEditBanner: Bool { userID != nil }
    private(set) var visitedHexCount: Int?
    private(set) var ownedHexCount: Int?
    private(set) var coins: Int?
    private(set) var maneuverCount: Int?
    private(set) var territoryCount: Int?
    private(set) var userName: String?

    @Resolvable<Resolver>
    init(
        authManager: AuthManager, profileService: ProfileService, bannerStore: BannerStore,
        tutorialQuests: TutorialQuestService
    ) {
        self.tutorialQuests = tutorialQuests
        self.authManager = authManager
        self.profileService = profileService
        self.bannerStore = bannerStore
    }

    func load() async {
        refreshBanner()
        if let cached = profileService.cachedSummary {
            apply(cached)
        }
        guard let summary = try? await profileService.fetchProfile(), !Task.isCancelled else { return }
        apply(summary)
    }

    private func apply(_ summary: ProfileSummary) {
        visitedHexCount = summary.visited
        ownedHexCount = summary.owned
        maneuverCount = summary.powerups.values.reduce(0, +)
        territoryCount = Set(summary.rankings.map { "\($0.type):\($0.id)" }).count
        coins = summary.coins
        userName = summary.userName
        userID = summary.userID
        if let userID {
            bannerStore.applySetupBanner(to: userID)
        }
        refreshBanner()
    }

    func refreshBanner() {
        banner = userID.map { bannerStore.banner(for: $0) } ?? .default
    }

    var isSigningOut: Bool { authManager.isTransitioning }

    func signOut() async {
        await authManager.signOut(userInitiated: true)
    }
}
