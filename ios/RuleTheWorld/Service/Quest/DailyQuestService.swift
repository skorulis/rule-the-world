import Foundation
import Observation

@Observable
@MainActor
final class DailyQuestService {
    private let service: AuthenticatedService
    private let profileService: ProfileService
    private let session: AccountSession
    private let seenStore: DailyQuestSeenStore
    private var revision = UUID()
    private var clockOffset: TimeInterval = 0
    private var resetRetryAt = Date.distantPast
    private var refreshRequested = false
    private var seenIDs: Set<String> = []
    private var viewingID: UUID?
    private var expired = false
    @ObservationIgnored var now: () -> Date = { Date() }
    private(set) var today: TodayResponse?
    private(set) var isLoading = false
    private(set) var claimingID: String?
    private(set) var errorMessage: String?

    init(service: AuthenticatedService, profileService: ProfileService,
         session: AccountSession, seenStore: DailyQuestSeenStore) {
        self.service = service
        self.profileService = profileService
        self.session = session
        self.seenStore = seenStore
    }

    var quests: [DailyQuest] { today?.quests.sorted { $0.rarity < $1.rarity } ?? [] }
    var hasExpired: Bool { expired || (today.map { $0.resetsAt <= serverDate } ?? true) }
    var unseenCount: Int { hasExpired ? 0 : quests.filter { !$0.claimed && !seenIDs.contains($0.id) }.count }
    var claimableCount: Int { hasExpired ? 0 : quests.filter { $0.completed && !$0.claimed }.count }
    var badgeCount: Int { unseenCount + claimableCount }
    var badgeAccessibilityValue: String {
        "\(unseenCount) new \(unseenCount == 1 ? "quest" : "quests"), "
            + "\(claimableCount) \(claimableCount == 1 ? "reward" : "rewards") ready to claim"
    }
    private var serverDate: Date { now().addingTimeInterval(clockOffset) }

    func reset() {
        revision = UUID()
        today = nil
        seenIDs = []
        viewingID = nil
        expired = false
        clockOffset = 0
        resetRetryAt = .distantPast
        refreshRequested = false
        isLoading = false
        claimingID = nil
        errorMessage = nil
    }

    func setViewing(_ id: UUID, visible: Bool) {
        if visible { viewingID = id } else if viewingID == id { viewingID = nil }
    }

    func load() async {
        let accountID = session.id
        guard session.isActive else { return }
        guard claimingID == nil else { refreshRequested = true; return }
        if hasExpired { expired = true }
        refreshRequested = false
        let requestID = UUID()
        revision = requestID
        isLoading = true
        errorMessage = nil
        defer { if revision == requestID { isLoading = false } }
        do {
            let response = try await service.fetchToday()
            guard session.isCurrent(accountID), !Task.isCancelled, revision == requestID else { return }
            try await apply(response, accountID: accountID, requestID: requestID)
        } catch {
            guard session.isCurrent(accountID), !Task.isCancelled, revision == requestID else { return }
            errorMessage = "Couldn't refresh quests. Connect and try again."
        }
        if refreshRequested && session.isCurrent(accountID) && !Task.isCancelled && revision == requestID {
            await load()
        }
    }

    func refresh() async {
        guard !isLoading else { refreshRequested = true; return }
        await load()
    }

    func remaining(at date: Date) -> Duration? {
        guard let today else { return nil }
        return .seconds(max(0, today.resetsAt.timeIntervalSince(date.addingTimeInterval(clockOffset))).rounded(.up))
    }

    func tick() async {
        guard session.isActive else { return }
        if hasExpired { expired = true }
        if refreshRequested && !isLoading && claimingID == nil {
            await load()
            return
        }
        guard hasExpired, today != nil, !isLoading, claimingID == nil, now() >= resetRetryAt else { return }
        resetRetryAt = now().addingTimeInterval(30)
        await load()
    }

    func runForeground() async {
        let accountID = session.id
        guard session.isActive else { return }
        await refresh()
        while !Task.isCancelled, session.isCurrent(accountID) {
            let delay = hasExpired ? 30 : (today.map { max(0.1, $0.resetsAt.timeIntervalSince(serverDate)) } ?? 30)
            do { try await Task.sleep(for: .seconds(min(delay, 30))) } catch { return }
            guard session.isCurrent(accountID) else { return }
            if today == nil || errorMessage != nil { await refresh() } else { await tick() }
        }
    }

    func claim(_ quest: DailyQuest) async throws -> QuestClaimResponse? {
        let accountID = session.id
        guard session.isActive, !hasExpired, claimingID == nil,
              let today, let current = quests.first(where: { $0.id == quest.id }),
              current.completed, !current.claimed else { return nil }
        let requestID = UUID()
        revision = requestID
        isLoading = false
        claimingID = quest.id
        errorMessage = nil
        defer { if revision == requestID { claimingID = nil } }
        do {
            let response = try await service.claimQuest(day: today.day, questId: quest.id)
            guard session.isCurrent(accountID), !Task.isCancelled, revision == requestID else { return nil }
            profileService.updateCoins(response.coins, accountID: accountID)
            try await apply(response.today, accountID: accountID, requestID: requestID)
            guard session.isCurrent(accountID), !Task.isCancelled, revision == requestID else { return nil }
            return response
        } catch {
            guard session.isCurrent(accountID), !Task.isCancelled, revision == requestID else { return nil }
            let refreshed = try? await service.fetchToday()
            guard session.isCurrent(accountID), !Task.isCancelled, revision == requestID else { return nil }
            if let refreshed { try? await apply(refreshed, accountID: accountID, requestID: requestID) }
            throw error
        }
    }

    private func apply(_ response: TodayResponse, accountID: UUID?, requestID: UUID) async throws {
        guard today.map({ response.day >= $0.day }) ?? true else { return }
        let stored = try await seenStore.seenIDs(day: response.day)
        guard session.isCurrent(accountID), !Task.isCancelled, revision == requestID else { return }
        clockOffset = response.serverNow.timeIntervalSince(now())
        seenIDs = stored
        today = response
        expired = response.resetsAt <= serverDate
        guard viewingID != nil, !hasExpired else { return }
        let ids = Set(response.quests.map(\.id))
        try await seenStore.markSeen(day: response.day, ids: ids)
        guard session.isCurrent(accountID), !Task.isCancelled, revision == requestID else { return }
        seenIDs.formUnion(ids)
    }
}
