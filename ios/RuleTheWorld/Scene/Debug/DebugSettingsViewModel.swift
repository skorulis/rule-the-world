import ASKCore
import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class DebugSettingsViewModel {
    var endpoint: NetworkEndpoint {
        didSet {
            guard endpoint != oldValue else { return }
            endpointService.endpoint = endpoint
            showRestartAlert = true
        }
    }
    var showRestartAlert = false
    private(set) var isAddingVisits = false
    private(set) var visitMessage: String?
    private(set) var isAddingMoney = false
    private(set) var moneyMessage: String?
    private(set) var isSendingPush = false
    private(set) var pushMessage: String?

    #if DEBUG
    private(set) var isResettingTutorial = false
    private(set) var tutorialMessage: String?
    #endif

    private let tutorialQuests: TutorialQuestService
    private let session: AccountSession
    private let endpointService: EndpointService
    private let locationService: LocationService
    private let captureService: LocationCaptureService
    private let service: AuthenticatedService
    private let notificationService: NotificationService

    @Resolvable<Resolver>
    init(
        endpointService: EndpointService,
        locationService: LocationService,
        captureService: LocationCaptureService,
        service: AuthenticatedService,
        notificationService: NotificationService,
        tutorialQuests: TutorialQuestService,
        session: AccountSession
    ) {
        self.tutorialQuests = tutorialQuests
        self.session = session
        self.endpointService = endpointService
        self.locationService = locationService
        self.captureService = captureService
        self.service = service
        self.notificationService = notificationService
        self.endpoint = endpointService.endpoint
    }

    #if DEBUG
    func resetTutorialQuests() async {
        let accountID = session.id
        guard session.isActive, !isResettingTutorial else { return }
        isResettingTutorial = true
        tutorialMessage = nil
        defer { isResettingTutorial = false }
        do {
            let refreshed = try await tutorialQuests.resetTutorialQuests()
            guard session.isCurrent(accountID), !Task.isCancelled else { return }
            tutorialMessage = refreshed ? "Tutorial quests reset. Return to the map to start again."
                : "Couldn't reset and refresh the tutorial. Wait for any claim to finish, then retry."
        } catch {
            guard session.isCurrent(accountID), !Task.isCancelled else { return }
            tutorialMessage = (error as? QuestRequestFailure)?.error
                ?? "Couldn't reset tutorial quests. A development server is required."
        }
    }
    #endif

    var canShowNotifications: Bool { notificationService.hasHost }

    func showSampleNotifications(queued: Bool) {
        guard canShowNotifications else { return }
        notificationService.show(AppNotification(title: "Exploration", message: "You discovered a new region"))
        guard queued else { return }
        notificationService.show(AppNotification(
            title: "New rank!",
            message: "You have gained the Burgess rank in Australia",
            icon: "rank-burgess",
            rarity: .common
        ))
        notificationService.show(AppNotification(
            title: "New rank!",
            message: "You have gained the Duke rank in Australia",
            icon: "rank-duke",
            rarity: .legendary
        ))
    }

    var hasLocation: Bool {
        locationService.latestSample != nil
    }

    var canAddVisits: Bool {
        hasLocation && !isAddingVisits
    }

    func addNearbyVisits() async {
        guard !isAddingVisits, let sample = locationService.latestSample else { return }
        isAddingVisits = true
        visitMessage = nil
        defer { isAddingVisits = false }
        do {
            try await captureService.addRandomNearbyVisits(near: sample.coordinate)
            visitMessage = "Added 5 visits and updated tile troops."
        } catch {
            visitMessage = error.localizedDescription
        }
    }

    func sendTestPush() async {
        guard !isSendingPush else { return }
        isSendingPush = true
        pushMessage = nil
        defer { isSendingPush = false }
        do {
            let response = try await service.sendTestPush()
            pushMessage = response.failed == 0
                ? "Sent to \(response.sent) of \(response.tokens) devices. Background the app to see it."
                : "\(response.failed) of \(response.tokens) devices failed: \(response.reasons.joined(separator: ", "))"
        } catch {
            pushMessage = error.localizedDescription
        }
    }

    func addMoney() async {
        guard !isAddingMoney else { return }
        isAddingMoney = true
        moneyMessage = nil
        defer { isAddingMoney = false }
        do {
            let response = try await service.addMoney()
            if let coins = response.coins {
                moneyMessage = "Added \(response.added) coins. Balance: \(coins)."
            } else {
                moneyMessage = "Added \(response.added) coins."
            }
        } catch {
            moneyMessage = error.localizedDescription
        }
    }
}
