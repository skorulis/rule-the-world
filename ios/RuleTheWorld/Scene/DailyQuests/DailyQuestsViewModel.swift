import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class DailyQuestsViewModel {
    private let service: AuthenticatedService
    private let profileService: ProfileService
    private let session: AccountSession
    private let syncService: HexVisitSyncService
    private let accountID: UUID?
    private var revision = UUID()
    private var clockOffset: TimeInterval = 0
    private var resetRetryAt = Date.distantPast
    private var refreshRequested = false
    @ObservationIgnored var now: () -> Date = { Date() }
    private(set) var today: TodayResponse?
    private(set) var isLoading = false
    private(set) var claimingID: String?
    private(set) var errorMessage: String?
    private(set) var revealPhase: RewardRevealPhase?
    private(set) var rewardCoins = 0
    private(set) var rewardRarity: Rarity = .common

    var isSyncing: Bool { syncService.isSyncing }
    var quests: [DailyQuest] { today?.quests.sorted { $0.rarity < $1.rarity } ?? [] }
    var isCurrentAccount: Bool { session.isActive && session.isCurrent(accountID) }
    var hasExpired: Bool { today.map { $0.resetsAt <= serverDate } ?? true }
    private var serverDate: Date { now().addingTimeInterval(clockOffset) }

    @Resolvable<Resolver>
    init(
        service: AuthenticatedService, profileService: ProfileService,
        session: AccountSession, syncService: HexVisitSyncService
    ) {
        self.service = service
        self.profileService = profileService
        self.session = session
        self.syncService = syncService
        self.accountID = session.id
    }

    func load(synchronize: Bool = true) async {
        guard isCurrentAccount else { return }
        guard claimingID == nil else { refreshRequested = true; return }
        refreshRequested = false
        let requestID = UUID()
        revision = requestID
        isLoading = true
        errorMessage = nil
        defer { if revision == requestID { isLoading = false } }
        if synchronize { try? await syncService.syncPendingVisits() }
        guard isCurrentAccount, !Task.isCancelled, revision == requestID else { return }
        do {
            let response = try await service.fetchToday()
            guard isCurrentAccount, !Task.isCancelled, revision == requestID else { return }
            apply(response)
        } catch {
            guard isCurrentAccount, !Task.isCancelled, revision == requestID else { return }
            errorMessage = "Couldn't refresh quests. Connect and try again."
        }
    }

    func remaining(at date: Date) -> Duration? {
        guard let today else { return nil }
        return .seconds(max(0, today.resetsAt.timeIntervalSince(date.addingTimeInterval(clockOffset))).rounded(.up))
    }

    func tick() async {
        guard isCurrentAccount else {
            revision = UUID()
            today = nil
            dismissReward()
            return
        }
        if refreshRequested && !isLoading && claimingID == nil {
            await load(synchronize: false)
            return
        }
        guard hasExpired, today != nil, !isLoading, claimingID == nil, now() >= resetRetryAt else { return }
        resetRetryAt = now().addingTimeInterval(30)
        await load(synchronize: false)
    }

    func claim(_ quest: DailyQuest) async {
        guard isCurrentAccount, !hasExpired, claimingID == nil,
              let today, let current = quests.first(where: { $0.id == quest.id }),
              current.completed, !current.claimed else { return }
        let requestID = UUID()
        revision = requestID
        isLoading = false
        claimingID = quest.id
        errorMessage = nil
        rewardCoins = 0
        rewardRarity = quest.rarity
        revealPhase = .opening
        let started = now()
        defer { if revision == requestID { claimingID = nil } }
        do {
            let response = try await service.claimQuest(day: today.day, questId: quest.id)
            guard isCurrentAccount, !Task.isCancelled, revision == requestID else { return }
            profileService.updateCoins(response.coins, accountID: accountID)
            apply(response.today)
            try await showReward(credited: response.credited, started: started, requestID: requestID)
        } catch {
            guard isCurrentAccount, revision == requestID else { return }
            dismissReward()
            guard !Task.isCancelled else { return }
            let refreshed = try? await service.fetchToday()
            guard isCurrentAccount, !Task.isCancelled, revision == requestID else { return }
            if let refreshed { apply(refreshed) }
            errorMessage = (error as? QuestRequestFailure)?.error ?? "Couldn't claim the reward. Refresh and try again."
        }
    }

    func dismissReward() {
        revealPhase = nil
        rewardCoins = 0
    }

    private func showReward(credited: Int, started: Date, requestID: UUID) async throws {
        guard credited > 0 else { dismissReward(); return }
        rewardCoins = credited
        let wait = 0.9 - now().timeIntervalSince(started)
        if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
        guard isCurrentAccount, !Task.isCancelled, revision == requestID else { return }
        revealPhase = .revealed
    }

    private func apply(_ response: TodayResponse) {
        guard today.map({ response.day >= $0.day }) ?? true else { return }
        clockOffset = response.serverNow.timeIntervalSince(now())
        today = response
    }
}
