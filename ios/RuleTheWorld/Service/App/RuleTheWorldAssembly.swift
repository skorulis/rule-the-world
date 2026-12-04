import ASKCore
import Foundation
import Knit
import KnitMacros
import SwiftUI

final class RuleTheWorldAssembly: AutoInitModuleAssembly {
    static var dependencies: [any Knit.ModuleAssembly.Type] = []
    typealias TargetResolver = Resolver

    private let purpose: IOCPurpose

    init() {
        self.purpose = .testing
    }

    init(purpose: IOCPurpose) {
        self.purpose = purpose
    }

    @MainActor func assemble(container: Container<TargetResolver>) {
        ASKCoreAssembly(purpose: purpose).assemble(container: container)

        container.register(MainPathRenderer.self) { MainPathRenderer(resolver: $0) }

        registerServices(container: container)
        registerStores(container: container)
        registerViewModels(container: container)
    }

    @MainActor
    private func registerServices(container: Container<TargetResolver>) {
        container.register(EndpointService.self) { _ in EndpointService() }
            .inObjectScope(.container)

        registerAnalytics(container: container)
        registerSupportServices(container: container)
        registerVisitSyncServices(container: container)
        registerAccountSession(container: container)
        container.register(URLSessionProtocol.self) {
            $0.endpointService().endpoint.makeSession()
        }
        .inObjectScope(.container)
        container.register(AuthService.self) {
            AuthService(baseURL: $0.endpointService().endpoint.baseURL, urlSession: $0.urlSessionProtocol())
        }
        .inObjectScope(.container)
        container.register(AppleAuthProviding.self) { _ in AppleAuthProvider() }
        .inObjectScope(.container)
        container.register(SocialAuthProviding.self) { _ in GoogleAuthProvider() }
        .inObjectScope(.container)
        container.register(AuthenticatedService.self) {
            AuthenticatedService(
                tokenStore: $0.authTokenStore(),
                baseURL: $0.endpointService().endpoint.baseURL,
                urlSession: $0.urlSessionProtocol()
            )
        }
        .inObjectScope(.container)
        container.register(HexTotalsProviding.self) { $0.authenticatedService() }
        .inObjectScope(.container)
        container.register(RegionLeadersProviding.self) { $0.authenticatedService() }
        .inObjectScope(.container)
        container.register(DailyQuestSeenStore.self) { DailyQuestSeenStore(database: $0.appDatabase()) }
            .inObjectScope(.container)
        registerTutorialQuests(container: container)
        container.register(DailyQuestService.self) {
            DailyQuestService(service: $0.authenticatedService(), profileService: $0.profileService(),
                              session: $0.accountSession(), seenStore: $0.dailyQuestSeenStore())
        }
        .inObjectScope(.container)
        container.register(ProfileService.self) {
            ProfileService(
                service: $0.authenticatedService(), store: $0.profileSummaryStore(), session: $0.accountSession(),
                analytics: $0.analyticsService()
            )
        }
        .inObjectScope(.container)
        container.register(AuthTokenStore.self) {
            AuthTokenStore(keyValueStore: $0.secureKeyValueStore())
        }
        .inObjectScope(.container)
    }

    @MainActor
    private func registerTutorialQuests(container: Container<TargetResolver>) {
        container.register(TutorialQuestService.self) {
            TutorialQuestService(service: $0.authenticatedService(), profileService: $0.profileService(),
                                 session: $0.accountSession())
        }
        .inObjectScope(.container)
    }

    @MainActor
    private func registerAnalytics(container: Container<TargetResolver>) {
        container.register(AnalyticsService.self) { resolver in
            #if DEBUG
            return AnalyticsService()
            #else
            let environment = ProcessInfo.processInfo.environment
            let endpoint = resolver.endpointService()
            guard AnalyticsConfiguration.allowsCollection(
                isDebug: false, isTesting: self.purpose == .testing,
                isPreview: environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1",
                endpoint: endpoint.endpoint
            ), environment["XCTestConfigurationFilePath"] == nil,
               let config = AnalyticsConfiguration(values: Bundle.main.infoDictionary ?? [:]) else {
                return AnalyticsService()
            }
            return AnalyticsService(transport: PostHogAnalyticsTransport(configuration: config),
                                    isEnabled: { endpoint.endpoint == .production })
            #endif
        }
        .inObjectScope(.container)
    }

    @MainActor
    private func registerAccountSession(container: Container<TargetResolver>) {
        container.register(AccountSession.self) { $0.appDatabase().session }
            .inObjectScope(.container)
        container.register(AuthManager.self) { resolver in
            AuthManager(
                service: resolver.authService(),
                authenticatedService: resolver.authenticatedService(),
                tokenStore: resolver.authTokenStore(),
                database: resolver.appDatabase(),
                visitStore: resolver.hexInfoStore(),
                profileStore: resolver.profileSummaryStore(),
                defaults: self.purpose == .testing ? nil : .standard,
                stopAccountWork: {
                    resolver.socialAuthProviding().signOut()
                    resolver.appleAuthProviding().signOut()
                    resolver.locationService().stop()
                    resolver.locationCaptureService().stop()
                    resolver.hexVisitSyncService().stop()
                    resolver.dailyQuestService().reset()
                    resolver.tutorialQuestService().reset()
                    resolver.backgroundVisitSyncScheduler().stop()
                    resolver.notificationService().reset()
                    resolver.bannerStore().clearSetupBanner()
                    resolver.pushNotificationService().unregister()
                },
                startAccountWork: {
                    let location = resolver.locationService()
                    location.enableTracking()
                    resolver.locationCaptureService().start(samples: location.samples)
                    resolver.pushNotificationService().accountDidSignIn()
                },
                analytics: resolver.analyticsService()
            )
        }
        .inObjectScope(.container)
    }

    @MainActor
    private func registerVisitSyncServices(container: Container<TargetResolver>) {
        container.register(LocationCaptureService.self) { resolver in
            LocationCaptureService(
                grid: resolver.hexGridService(),
                store: resolver.hexInfoStore(),
                logStore: resolver.hexVisitLogStore(),
                onNewDailyHex: resolver.hexVisitSyncService().requestImmediateSync,
                onBackgroundVisit: resolver.backgroundVisitSyncScheduler().visitRecordedInBackground
            )
        }
        .inObjectScope(.container)
        container.register(HexVisitSyncService.self) {
            HexVisitSyncService(
                store: $0.hexVisitLogStore(),
                hexInfoStore: $0.hexInfoStore(),
                uploader: $0.authenticatedService(),
                tokenStore: $0.authTokenStore(),
                profileStore: $0.profileSummaryStore(),
                notificationService: $0.notificationService(),
                rankNotifications: RankNotificationBuilder(
                    catalog: $0.rankCatalog(), regionNames: $0.regionNameCatalog()
                )
            )
        }
        .inObjectScope(.container)
        container.register(BackgroundVisitSyncScheduler.self) {
            BackgroundVisitSyncScheduler(
                syncService: $0.hexVisitSyncService(),
                store: $0.hexVisitLogStore(),
                tokenStore: $0.authTokenStore(),
                keyValueStore: $0.pKeyValueStore()
            )
        }
        .inObjectScope(.container)
    }

    @MainActor
    private func registerSupportServices(container: Container<TargetResolver>) {
        container.register(NotificationService.self) { _ in NotificationService() }
            .inObjectScope(.container)
        container.register(HexGridService.self) { _ in HexGridService() }
            .inObjectScope(.container)
        container.register(RegionNameCatalog.self) { _ in RegionNameCatalog() }
            .inObjectScope(.container)
        container.register(ManeuverCatalog.self) { _ in ManeuverCatalog() }
            .inObjectScope(.container)
        container.register(LootBoxCatalog.self) { _ in LootBoxCatalog() }
            .inObjectScope(.container)
        container.register(RankCatalog.self) { _ in RankCatalog() }
            .inObjectScope(.container)
        container.register(RegionBoundaryProviding.self) { _ in RegionBoundaryService() }
            .inObjectScope(.container)
        container.register(DeviceIntegrityService.self) { _ in DeviceIntegrityService() }
            .inObjectScope(.container)
        container.register(PushNotificationService.self) {
            PushNotificationService(
                service: $0.authenticatedService(), tokenStore: $0.authTokenStore(),
                keyValueStore: $0.pKeyValueStore(), notificationService: $0.notificationService()
            )
        }
        .inObjectScope(.container)
        container.register(LocationService.self) { resolver in
            LocationService(lastLocationStore: resolver.lastLocationStore(), isDeviceCompromised: {
                #if targetEnvironment(simulator)
                return false
                #else
                return resolver.deviceIntegrityService().isCompromised
                #endif
            })
        }
        .inObjectScope(.container)
    }

    @MainActor
    private func registerStores(container: Container<TargetResolver>) {
        container.register(AppDatabase.self) { _ in
            do {
                return try self.purpose == .testing ? AppDatabase.inMemory() : AppDatabase.onDisk()
            } catch {
                fatalError("Failed to open database: \(error)")
            }
        }
        .inObjectScope(.container)
        container.register(HexInfoStore.self) { HexInfoStore(database: $0.appDatabase()) }
            .inObjectScope(.container)
        container.register(HexVisitLogStore.self) { HexVisitLogStore(database: $0.appDatabase()) }
            .inObjectScope(.container)
        container.register(ProfileSummaryStore.self) { ProfileSummaryStore(keyValueStore: $0.pKeyValueStore()) }
            .inObjectScope(.container)
        container.register(BannerStore.self) { BannerStore(keyValueStore: $0.pKeyValueStore()) }
            .inObjectScope(.container)
        container.register(LastLocationStore.self) { LastLocationStore(keyValueStore: $0.pKeyValueStore()) }
            .inObjectScope(.container)
    }

    @MainActor
    private func registerViewModels(container: Container<TargetResolver>) {
        container.register(ContentViewModel.self) { ContentViewModel.make(resolver: $0) }
        container.register(LoginViewModel.self) { LoginViewModel.make(resolver: $0) }
        container.register(HexMapViewModel.self) { HexMapViewModel.make(resolver: $0) }
        container.register(HexVisitLogListViewModel.self) { HexVisitLogListViewModel.make(resolver: $0) }
        container.register(ProfileViewModel.self) { ProfileViewModel.make(resolver: $0) }
        container.register(StatsViewModel.self) { StatsViewModel.make(resolver: $0) }
        container.register(LeaderboardsViewModel.self) { LeaderboardsViewModel.make(resolver: $0) }
        container.register(EventLogViewModel.self) { EventLogViewModel.make(resolver: $0) }
        container.register(DeleteAccountViewModel.self) { DeleteAccountViewModel.make(resolver: $0) }
        container.register(BannerEditorViewModel.self) { (resolver: Resolver, userID: String) in
            BannerEditorViewModel.make(resolver: resolver, userID: userID)
        }
        container.register(TerritoriesViewModel.self) { TerritoriesViewModel.make(resolver: $0) }
        container.register(DailyQuestsViewModel.self) { DailyQuestsViewModel.make(resolver: $0) }
        container.register(ShopViewModel.self) { ShopViewModel.make(resolver: $0) }
        container.register(ManeuverInventoryViewModel.self) { ManeuverInventoryViewModel.make(resolver: $0) }
        container.register(DebugSettingsViewModel.self) { DebugSettingsViewModel.make(resolver: $0) }
    }
}

extension RuleTheWorldAssembly {
    @MainActor static func testing() -> ScopedModuleAssembler<Resolver> {
        ScopedModuleAssembler<Resolver>([RuleTheWorldAssembly()])
    }
}
