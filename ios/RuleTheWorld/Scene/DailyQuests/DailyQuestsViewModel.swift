import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class DailyQuestsViewModel {
    let dailyReward: DailyRewardViewModel
    let stipend: StipendViewModel
    private let tutorialQuests: TutorialQuestService
    private let profileService: ProfileService
    private var rewardsRevision = UUID()
    private var hasLoadedRewards = false
    private(set) var rewardsErrorMessage: String?
    private let questsService: DailyQuestService
    private let session: AccountSession
    private let syncService: HexVisitSyncService
    private let accountID: UUID?
    private let viewingID = UUID()
    private var revision = UUID()
    private var refreshRequested = false
    @ObservationIgnored var now: () -> Date = { Date() } {
        didSet { questsService.now = now }
    }
    private var claimError: String?
    private(set) var claimingID: String?
    private(set) var revealPhase: RewardRevealPhase?
    private(set) var rewardCoins = 0
    private(set) var rewardRarity: Rarity = .common

    var today: TodayResponse? { isCurrentAccount ? questsService.today : nil }
    var isLoading: Bool { questsService.isLoading }
    var errorMessage: String? { claimError ?? questsService.errorMessage }
    var isSyncing: Bool { syncService.isSyncing }
    var quests: [DailyQuest] { isCurrentAccount ? questsService.quests : [] }
    var isCurrentAccount: Bool { session.isActive && session.isCurrent(accountID) }
    var hasExpired: Bool { questsService.hasExpired }

    @Resolvable<Resolver>
    init(
        questsService: DailyQuestService, session: AccountSession, syncService: HexVisitSyncService,
        service: AuthenticatedService, profileService: ProfileService, tutorialQuests: TutorialQuestService,
        analytics: AnalyticsService? = nil
    ) {
        self.tutorialQuests = tutorialQuests
        self.profileService = profileService
        self.dailyReward = DailyRewardViewModel(service: service, profileService: profileService, analytics: analytics)
        self.stipend = StipendViewModel(service: service, profileService: profileService, analytics: analytics)
        self.questsService = questsService
        self.session = session
        self.syncService = syncService
        self.accountID = session.id
    }

    func loadRewards() async {
        guard isCurrentAccount, !dailyReward.isClaiming, !stipend.isCollecting else { return }
        let requestID = UUID()
        rewardsRevision = requestID
        rewardsErrorMessage = nil
        if !hasLoadedRewards, let summary = profileService.cachedSummary {
            applyRewards(summary)
        }
        hasLoadedRewards = true
        let boxAvailability = dailyReward.availableAt
        let stipendAvailability = stipend.availableAt
        do {
            let summary = try await profileService.fetchProfile()
            guard isCurrentAccount, !Task.isCancelled, rewardsRevision == requestID,
                  !dailyReward.isClaiming, !stipend.isCollecting,
                  dailyReward.availableAt == boxAvailability, stipend.availableAt == stipendAvailability else { return }
            applyRewards(summary)
        } catch {
            guard isCurrentAccount, !Task.isCancelled, rewardsRevision == requestID else { return }
            rewardsErrorMessage = "Couldn't refresh daily rewards. Try again."
        }
    }

    func rewardClaimed() async {
        rewardsRevision = UUID()
        await loadRewards()
    }

    func stipendCollected(_ response: StipendResponse) async {
        guard isCurrentAccount else { return }
        profileService.updateCoins(response.coins, accountID: accountID)
        await tutorialQuests.refresh()
        guard isCurrentAccount, !Task.isCancelled else { return }
        await rewardClaimed()
    }

    private func applyRewards(_ summary: ProfileSummary) {
        dailyReward.update(availableAt: summary.dailyRewardAvailableAt)
        stipend.update(availableAt: summary.stipendAvailableAt, amount: summary.stipend)
    }

    func setVisible(_ visible: Bool) {
        guard isCurrentAccount else { return }
        questsService.setViewing(viewingID, visible: visible)
    }

    func load(synchronize: Bool = true) async {
        guard isCurrentAccount else { return }
        guard claimingID == nil else { refreshRequested = true; return }
        refreshRequested = false
        claimError = nil
        if synchronize { try? await syncService.syncPendingVisits() }
        guard isCurrentAccount, !Task.isCancelled else { return }
        await questsService.load()
    }

    func remaining(at date: Date) -> Duration? {
        questsService.remaining(at: date)
    }

    func tick() async {
        guard isCurrentAccount else {
            revision = UUID()
            dismissReward()
            return
        }
        if refreshRequested && claimingID == nil {
            await load(synchronize: false)
            return
        }
        guard claimingID == nil else { return }
        await questsService.tick()
    }

    func claim(_ quest: DailyQuest) async {
        guard isCurrentAccount, !hasExpired, claimingID == nil,
              let current = quests.first(where: { $0.id == quest.id }),
              current.completed, !current.claimed else { return }
        let requestID = UUID()
        revision = requestID
        claimingID = quest.id
        claimError = nil
        rewardCoins = 0
        rewardRarity = quest.rarity
        revealPhase = .opening
        let started = now()
        defer { if revision == requestID { claimingID = nil } }
        do {
            guard let response = try await questsService.claim(quest) else { dismissReward(); return }
            guard isCurrentAccount, !Task.isCancelled, revision == requestID else { return }
            try await showReward(credited: response.credited, started: started, requestID: requestID)
        } catch {
            guard isCurrentAccount, revision == requestID else { return }
            dismissReward()
            guard !Task.isCancelled else { return }
            claimError = (error as? QuestRequestFailure)?.error ?? "Couldn't claim the reward. Refresh and try again."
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
}
