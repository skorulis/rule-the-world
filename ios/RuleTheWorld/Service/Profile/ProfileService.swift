import Foundation

/// Fetches the profile and keeps the cached summary in `ProfileSummaryStore` up to date.
@MainActor
final class ProfileService {
    private let service: AuthenticatedService
    private let store: ProfileSummaryStore
    private let session: AccountSession

    init(service: AuthenticatedService, store: ProfileSummaryStore, session: AccountSession) {
        self.service = service
        self.store = store
        self.session = session
    }

    var cachedSummary: ProfileSummary? {
        session.isActive ? store.summary : nil
    }

    func updateCoins(_ coins: Int, accountID: UUID?) {
        guard session.isActive, session.isCurrent(accountID) else { return }
        store.update(coins: coins)
    }

    func fetchProfile() async throws -> ProfileSummary {
        let id = session.id
        guard session.isActive, session.isCurrent(id) else { throw CancellationError() }
        let summary = try await service.fetchProfile()
        guard session.isActive, session.isCurrent(id) else { throw CancellationError() }
        store.save(summary)
        return summary
    }
}
