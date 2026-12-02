import Foundation
import Observation

/// Drives the once-per-UTC-day coin stipend. Hosts feed it the server's
/// `stipendAvailableAt` and per-day `stipend` via `update(availableAt:amount:)`
/// after loading the profile.
@Observable
@MainActor
final class StipendViewModel {
    private let service: AuthenticatedService
    private let profileService: ProfileService
    private let now: () -> Date
    private let analytics: AnalyticsService
    private(set) var availableAt: Date?
    private(set) var amount: Int?
    private(set) var isCollecting = false
    private(set) var errorMessage: String?
    var collected: Int?

    init(service: AuthenticatedService, profileService: ProfileService,
         now: @escaping () -> Date = { Date() }, analytics: AnalyticsService? = nil) {
        self.analytics = analytics ?? AnalyticsService()
        self.service = service
        self.profileService = profileService
        self.now = now
    }

    func update(availableAt: Date?, amount: Int?) {
        self.availableAt = availableAt
        self.amount = amount
    }

    /// The server stamps the request time (with milliseconds) as `availableAt` to mean
    /// "available now", so a fresh value can sit a fraction of a second in the future
    /// of the timeline tick that renders the button. Tolerate that skew; genuine future
    /// values are exact UTC midnights.
    private static let availabilityTolerance: TimeInterval = 1

    func isAvailable(at date: Date) -> Bool {
        availableAt.map { $0.timeIntervalSince(date) <= Self.availabilityTolerance } ?? false
    }

    /// Seconds until the next stipend, rounded up so the countdown never shows zero while locked.
    func remaining(at date: Date) -> Duration? {
        guard let availableAt, availableAt > date else { return nil }
        return .seconds(availableAt.timeIntervalSince(date).rounded(.up))
    }

    @discardableResult
    func collect() async -> StipendResponse? {
        let accountID = profileService.accountID
        guard profileService.isCurrent(accountID), !isCollecting else { return nil }
        let generation = analytics.generation
        analytics.capture(.action(.stipend, .attempted))
        isCollecting = true
        errorMessage = nil
        defer { isCollecting = false }
        do {
            let response = try await service.collectStipend()
            guard profileService.isCurrent(accountID), !Task.isCancelled else { return nil }
            availableAt = DailyRewardViewModel.nextReset(after: now())
            collected = response.stipend
            analytics.capture(.action(.stipend, .succeeded, count: response.stipend), generation: generation)
            return response
        } catch {
            guard profileService.isCurrent(accountID), !Task.isCancelled, !(error is CancellationError) else {
                return nil
            }
            analytics.capture(.action(.stipend, .failed, failure: AnalyticsFailure(error: error)),
                              generation: generation)
            // The server rejects repeat collections with a status ASKCore surfaces as a generic
            // error, so resync from the profile to tell "already collected" from a real failure.
            let summary = try? await profileService.fetchProfile()
            guard profileService.isCurrent(accountID), !Task.isCancelled else { return nil }
            if let serverAvailableAt = summary?.stipendAvailableAt,
               serverAvailableAt > now() {
                availableAt = serverAvailableAt
            } else {
                errorMessage = "Couldn't collect your stipend. Try again."
            }
            return nil
        }
    }
}
