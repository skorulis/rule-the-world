import Foundation

/// Fetches the profile and keeps the cached summary in `ProfileSummaryStore` up to date.
@MainActor
final class ProfileService {
    private let service: AuthenticatedService
    private let store: ProfileSummaryStore
    private let session: AccountSession
    private let analytics: AnalyticsService

    init(service: AuthenticatedService, store: ProfileSummaryStore, session: AccountSession,
         analytics: AnalyticsService? = nil) {
        self.service = service
        self.store = store
        self.session = session
        self.analytics = analytics ?? AnalyticsService()
    }

    var accountID: UUID? { session.isActive ? session.id : nil }

    func isCurrent(_ accountID: UUID?) -> Bool {
        session.isActive && session.isCurrent(accountID)
    }

    func restoreAnalyticsIdentity() async {
        guard session.isActive, analytics.isCollecting else { return }
        analytics.identify(cachedSummary?.userID)
        _ = try? await fetchProfile()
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
        analytics.identify(summary.userID)
        return summary
    }
}
