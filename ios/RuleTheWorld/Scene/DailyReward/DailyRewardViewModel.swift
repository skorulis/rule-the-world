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
    private(set) var availableAt: Date?
    private(set) var isClaiming = false
    private(set) var errorMessage: String?
    var reward: PowerUpDefinition?

    init(service: AuthenticatedService, profileService: ProfileService, now: @escaping () -> Date = { Date() }) {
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

    @discardableResult
    func claim() async -> DailyRewardResponse? {
        guard !isClaiming else { return nil }
        isClaiming = true
        errorMessage = nil
        defer { isClaiming = false }
        do {
            let response = try await service.claimDailyReward()
            availableAt = Self.nextReset(after: now())
            reward = response.powerup
            return response
        } catch {
            // The server rejects repeat claims with a status ASKCore surfaces as a generic error,
            // so resync from the profile to tell "already claimed" apart from a real failure.
            if let summary = try? await profileService.fetchProfile(),
               let serverAvailableAt = summary.dailyRewardAvailableAt,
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
