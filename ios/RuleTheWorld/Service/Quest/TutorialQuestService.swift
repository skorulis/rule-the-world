import Foundation
import Observation

@Observable
@MainActor
final class TutorialQuestService {
    private let service: AuthenticatedService
    private let profileService: ProfileService
    private let session: AccountSession
    private var revision = UUID()
    private var refreshRequested = false
    private(set) var activeQuest: TutorialQuest?
    private(set) var unlockedFeatures: Set<TutorialFeature> = []
    private(set) var hasLoaded = false
    private(set) var isLoading = false
    private(set) var isClaiming = false
    private(set) var errorMessage: String?

    var dailyRewardsUnlocked: Bool { isUnlocked(.dailyRewards) }

    func isUnlocked(_ feature: TutorialFeature) -> Bool {
        unlockedFeatures.contains(feature)
    }

    init(service: AuthenticatedService, profileService: ProfileService, session: AccountSession) {
        self.service = service
        self.profileService = profileService
        self.session = session
    }

    func reset() {
        revision = UUID()
        activeQuest = nil
        hasLoaded = false
        unlockedFeatures = []
        isLoading = false
        isClaiming = false
        refreshRequested = false
        errorMessage = nil
    }

    func refresh() async {
        let accountID = session.id
        guard session.isActive else { return }
        guard !isLoading, !isClaiming else { refreshRequested = true; return }
        let requestID = UUID()
        revision = requestID
        refreshRequested = false
        isLoading = true
        defer { if revision == requestID { isLoading = false } }
        errorMessage = nil
        do {
            let response = try await service.fetchTutorialQuests()
            guard session.isCurrent(accountID), revision == requestID, !Task.isCancelled else { return }
            activeQuest = response.activeQuest
            unlockedFeatures = response.features
            hasLoaded = true
        } catch {
            guard session.isCurrent(accountID), revision == requestID, !Task.isCancelled else { return }
            errorMessage = "Couldn't refresh your tutorial. Connect and retry."
        }
        guard session.isCurrent(accountID), revision == requestID else { return }
        isLoading = false
        if refreshRequested, !Task.isCancelled { await refresh() }
    }

    func claim() async {
        let accountID = session.id
        guard session.isActive, !isClaiming, let quest = activeQuest, quest.completed else { return }
        let requestID = UUID()
        revision = requestID
        isLoading = false
        isClaiming = true
        defer { if revision == requestID { isClaiming = false } }
        errorMessage = nil
        do {
            let response = try await service.claimTutorialQuest(questId: quest.id)
            guard session.isCurrent(accountID), revision == requestID, !Task.isCancelled else { return }
            profileService.updateCoins(response.coins, accountID: accountID)
            activeQuest = response.activeQuest
            unlockedFeatures = response.features
            hasLoaded = true
        } catch {
            guard session.isCurrent(accountID), revision == requestID, !Task.isCancelled else { return }
            errorMessage = (error as? QuestRequestFailure)?.error ?? "Couldn't claim your reward. Connect and retry."
            await reconcileClaim(accountID: accountID, requestID: requestID)
        }
        guard session.isCurrent(accountID), revision == requestID else { return }
        isClaiming = false
        if refreshRequested, !Task.isCancelled { await refresh() }
    }

    private func reconcileClaim(accountID: UUID?, requestID: UUID) async {
        if let response = try? await service.fetchTutorialQuests() {
            guard session.isCurrent(accountID), revision == requestID, !Task.isCancelled else { return }
            activeQuest = response.activeQuest
            unlockedFeatures = response.features
            hasLoaded = true
        }
        guard session.isCurrent(accountID), revision == requestID, !Task.isCancelled else { return }
        if let summary = try? await service.fetchProfile(), let coins = summary.coins {
            guard session.isCurrent(accountID), revision == requestID, !Task.isCancelled else { return }
            profileService.updateCoins(coins, accountID: accountID)
        }
    }

    #if DEBUG
    func resetTutorialQuests() async throws -> Bool {
        let accountID = session.id
        guard session.isActive, !isClaiming else { return false }
        let requestID = UUID()
        revision = requestID
        isLoading = false
        isClaiming = true
        defer { if revision == requestID { isClaiming = false } }
        let response = try await service.resetTutorialQuests()
        guard session.isCurrent(accountID), revision == requestID,
              !Task.isCancelled, response.reset else { return false }
        activeQuest = nil
        hasLoaded = false
        unlockedFeatures = []
        isClaiming = false
        await refresh()
        return session.isCurrent(accountID) && !Task.isCancelled && hasLoaded
    }
    #endif

    func runForeground() async {
        let accountID = session.id
        while !Task.isCancelled, session.isCurrent(accountID), session.isActive {
            await refresh()
            do { try await Task.sleep(for: .seconds(30)) } catch { return }
        }
    }
}
