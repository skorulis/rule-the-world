import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class LeaderboardsViewModel {
    private let service: AuthenticatedService
    private let session: AccountSession
    private let accountID: UUID?
    private(set) var leaderboards: GlobalLeaderboards?
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var message: String?
    var selectedMetric: LeaderboardMetric = .troops

    var selectedBoard: GlobalLeaderboards.Board? {
        switch selectedMetric {
        case .troops: leaderboards?.troops
        case .coinsEarned: leaderboards?.coinsEarned
        }
    }

    @Resolvable<Resolver>
    init(service: AuthenticatedService, session: AccountSession) {
        self.service = service
        self.session = session
        self.accountID = session.id
    }

    func load() async {
        guard !isLoading, session.isActive, session.isCurrent(accountID) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let response = try await service.fetchLeaderboards()
            guard session.isActive, session.isCurrent(accountID), !Task.isCancelled else { return }
            leaderboards = response
            hasLoaded = true
            message = nil
        } catch {
            guard session.isActive, session.isCurrent(accountID), !Task.isCancelled else { return }
            hasLoaded = true
            message = "Couldn't load leaderboards. Please try again."
        }
    }
}
