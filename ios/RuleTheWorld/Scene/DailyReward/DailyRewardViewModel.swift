import Foundation
import Observation

/// Drives the once-per-UTC-day "Common Daily Box". Hosts feed it the server's
/// `dailyRewardAvailableAt` via `update(availableAt:)` after loading the profile.
@Observable
@MainActor
final class DailyRewardViewModel {
    private let service: AuthenticatedService
    private let profileService: ProfileService
    private let now: () -> Date
    private let analytics: AnalyticsService
    private(set) var availableAt: Date?
    private(set) var isClaiming = false
    private(set) var errorMessage: String?
    private(set) var revealPhase: RewardRevealPhase?
    var reward: ManeuverDefinition?

    init(service: AuthenticatedService, profileService: ProfileService,
         now: @escaping () -> Date = { Date() }, analytics: AnalyticsService? = nil) {
        self.analytics = analytics ?? AnalyticsService()
        self.service = service
        self.profileService = profileService
        self.now = now
    }

    func update(availableAt: Date?) {
        self.availableAt = availableAt
    }

    /// The server stamps the request time (with milliseconds) as `availableAt` to mean
    /// "available now", so a fresh value can sit a fraction of a second in the future
    /// of the timeline tick that renders the button. Tolerate that skew; genuine future
    /// values are exact UTC midnights.
    private static let availabilityTolerance: TimeInterval = 1

    func isAvailable(at date: Date) -> Bool {
        availableAt.map { $0.timeIntervalSince(date) <= Self.availabilityTolerance } ?? false
    }

    /// Seconds until the next box, rounded up so the countdown never shows zero while locked.
    func remaining(at date: Date) -> Duration? {
        guard let availableAt, availableAt > date else { return nil }
        return .seconds(availableAt.timeIntervalSince(date).rounded(.up))
    }

    /// Runs the claim behind the reveal ceremony's `opening` phase and flips
    /// to `revealed` once it lands, keeping a minimum opening duration so
    /// fast responses still read as a reveal. Returns the claim response.
    @discardableResult
    func open() async -> DailyRewardResponse? {
        revealPhase = .opening
        let started = now()
        guard let response = await claim() else {
            revealPhase = nil
            return nil
        }
        let wait = 0.9 - now().timeIntervalSince(started)
        if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
        guard !Task.isCancelled else { return nil }
        revealPhase = .revealed
        return response
    }

    func dismissReward() {
        revealPhase = nil
        reward = nil
    }

    @discardableResult
    func claim() async -> DailyRewardResponse? {
        let accountID = profileService.accountID
        guard profileService.isCurrent(accountID), !isClaiming else { return nil }
        let generation = analytics.generation
        analytics.capture(.action(.dailyReward, .attempted))
        isClaiming = true
        errorMessage = nil
        defer { isClaiming = false }
        do {
            let response = try await service.claimDailyReward()
            guard profileService.isCurrent(accountID), !Task.isCancelled else { return nil }
            availableAt = Self.nextReset(after: now())
            reward = response.powerup
            analytics.capture(.action(.dailyReward, .succeeded, itemID: response.powerup.id,
                                      itemType: response.powerup.type, rarity: response.powerup.rarity),
                              generation: generation)
            return response
        } catch {
            guard profileService.isCurrent(accountID), !Task.isCancelled, !(error is CancellationError) else {
                return nil
            }
            analytics.capture(.action(.dailyReward, .failed, failure: AnalyticsFailure(error: error)),
                              generation: generation)
            // The server rejects repeat claims with a status ASKCore surfaces as a generic error,
            // so resync from the profile to tell "already claimed" apart from a real failure.
            let summary = try? await profileService.fetchProfile()
            guard profileService.isCurrent(accountID), !Task.isCancelled else { return nil }
            if let serverAvailableAt = summary?.dailyRewardAvailableAt,
               serverAvailableAt > now() {
                availableAt = serverAvailableAt
            } else {
                errorMessage = "Couldn't open the daily box. Try again."
            }
            return nil
        }
    }

    /// The next 00:00 UTC strictly after `date`.
    static func nextReset(after date: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))!
    }
}
