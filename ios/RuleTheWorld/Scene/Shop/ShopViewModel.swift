import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class ShopViewModel {
    struct OpenedBox: Identifiable {
        let id = UUID()
        let box: LootBoxDefinition
        let rewards: [ManeuverDefinition]

        var topRarity: Rarity {
            rewards.map(\.rarity).max() ?? box.rarity
        }

        var summary: String {
            rewards.reduce(into: [:]) { $0[$1.displayName, default: 0] += 1 }
                .sorted { $0.key < $1.key }
                .map { $0.value > 1 ? "\($0.key) ×\($0.value)" : $0.key }
                .joined(separator: "\n")
        }
    }

    private let service: AuthenticatedService
    private let profileService: ProfileService
    private let analytics: AnalyticsService
    let boxes: [LootBoxDefinition]
    private(set) var coins: Int?
    private(set) var isPurchasing = false
    private(set) var errorMessage: String?
    var openedBox: OpenedBox?

    @Resolvable<Resolver>
    init(service: AuthenticatedService, profileService: ProfileService, lootBoxes: LootBoxCatalog,
         analytics: AnalyticsService? = nil) {
        self.analytics = analytics ?? AnalyticsService()
        self.service = service
        self.profileService = profileService
        self.boxes = lootBoxes.all
    }

    func load() async {
        coins = profileService.cachedSummary?.coins ?? coins
        guard let summary = try? await profileService.fetchProfile(), !Task.isCancelled else { return }
        coins = summary.coins
    }

    func canAfford(_ box: LootBoxDefinition, count: Int) -> Bool {
        (coins ?? 0) >= box.cost * count
    }

    func purchase(box: LootBoxDefinition, count: Int) async {
        let accountID = profileService.accountID
        guard profileService.isCurrent(accountID), !isPurchasing, count > 0 else { return }
        let generation = analytics.generation
        let totalCost = box.cost.multipliedReportingOverflow(by: count)
        func track(_ outcome: AnalyticsOutcome, failure: AnalyticsFailure? = nil) {
            guard profileService.isCurrent(accountID), !Task.isCancelled else { return }
            analytics.capture(.action(.lootBoxPurchase, outcome, itemID: box.id, count: count,
                                      coinCost: totalCost.overflow ? nil : totalCost.partialValue,
                                      failure: failure, rarity: box.rarity), generation: generation)
        }
        track(.attempted)
        isPurchasing = true
        errorMessage = nil
        defer { isPurchasing = false }
        do {
            let response = try await service.purchaseLootBox(id: box.id, count: count)
            guard profileService.isCurrent(accountID), !Task.isCancelled else { return }
            coins = response.coins
            openedBox = OpenedBox(box: box, rewards: response.rewards)
            track(.succeeded)
        } catch let error as LootBoxPurchaseFailure {
            guard profileService.isCurrent(accountID), !Task.isCancelled else { return }
            track(.failed, failure: .rejected)
            errorMessage = error.error
        } catch {
            guard profileService.isCurrent(accountID), !Task.isCancelled, !(error is CancellationError) else { return }
            track(.failed, failure: AnalyticsFailure(error: error))
            errorMessage = "Couldn't buy \(box.name)."
        }
    }
}
