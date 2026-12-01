import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class StatsViewModel {
    private let service: AuthenticatedService
    private let session: AccountSession
    private let accountID: UUID?
    private(set) var stats: PlayerStats?
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var message: String?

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
            let stats = try await service.fetchStats()
            guard session.isActive, session.isCurrent(accountID), !Task.isCancelled else { return }
            self.stats = stats
            hasLoaded = true
            message = nil
        } catch {
            guard session.isActive, session.isCurrent(accountID), !Task.isCancelled else { return }
            hasLoaded = true
            message = "Couldn't load your stats. Please try again."
        }
    }
}
