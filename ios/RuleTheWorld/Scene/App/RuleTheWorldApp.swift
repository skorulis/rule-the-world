import ASKCoordinator
import ASKCore
import GoogleSignIn
import Knit
import SwiftUI

@main
struct RuleTheWorldApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var signedOutCoordinator = Coordinator(root: MainPath.signedOut)
    private let assembler: ScopedModuleAssembler<Resolver> = {
        let assembler = ScopedModuleAssembler<Resolver>(
            [
                RuleTheWorldAssembly(purpose: .normal)
            ]
        )
        return assembler
    }()

    private let integrityService: DeviceIntegrityService?
    private let locationService: LocationService?
    private let captureService: LocationCaptureService?
    private let authManager: AuthManager?
    private let visitSyncService: HexVisitSyncService?
    private let backgroundSyncScheduler: BackgroundVisitSyncScheduler?
    private let pushService: PushNotificationService?
    private let analytics: AnalyticsService?

    private var shouldSyncVisits: Bool {
        scenePhase == .active && authManager?.isSignedIn == true
    }

    init() {
        guard !ProcessInfo.isRunningTests else {
            integrityService = nil
            locationService = nil
            captureService = nil
            authManager = nil
            visitSyncService = nil
            backgroundSyncScheduler = nil
            pushService = nil
            analytics = nil
            return
        }
        self.analytics = assembler.resolver.analyticsService()
        let integrityService = assembler.resolver.deviceIntegrityService()
        integrityService.check()
        let locationService = assembler.resolver.locationService()
        let captureService = assembler.resolver.locationCaptureService()
        let authManager = assembler.resolver.authManager()
        if authManager.isSignedIn, !Self.isCompromised(integrityService) {
            locationService.enableTracking(acceptingSamplesSince: .distantPast)
            captureService.start(samples: locationService.samples)
        }
        self.integrityService = integrityService
        self.locationService = locationService
        self.captureService = captureService
        self.authManager = authManager
        self.visitSyncService = assembler.resolver.hexVisitSyncService()
        self.backgroundSyncScheduler = assembler.resolver.backgroundVisitSyncScheduler()
        self.pushService = assembler.resolver.pushNotificationService()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if ProcessInfo.isRunningTests {
                    Color.clear
                } else if Self.isCompromised(integrityService) {
                    UnsupportedDeviceView()
                } else if authManager?.isCleaningUp == true {
                    ProgressView("Preparing account…")
                } else if let authManager, let error = authManager.cleanupError {
                    VStack(spacing: 16) {
                        Text(error)
                        Button("Retry cleanup") { Task { await authManager.signOut() } }
                    }
                    .padding()
                } else if let authManager, authManager.isSignedIn {
                    if authManager.needsBannerSetup {
                        BannerSetupView { authManager.completeBannerSetup() }
                            .analyticsScreen(.bannerSetup, analytics: analytics)
                            .environment(\.resolver, assembler.resolver)
                    } else if let locationService, !locationService.hasLocationAccess {
                        LocationPermissionView(locationService: locationService)
                            .analyticsScreen(.locationPermission, analytics: analytics)
                    } else if let pushService, pushService.shouldAsk {
                        NotificationPermissionView(pushService: pushService)
                            .analyticsScreen(.notificationPermission, analytics: analytics)
                    } else {
                        ContentView(model: ContentViewModel.make(resolver: assembler.resolver))
                            .environment(\.resolver, assembler.resolver)
                            .id(authManager.sessionID)
                    }
                } else {
                    CoordinatorView(coordinator: signedOutCoordinator)
                        .withRenderers(resolver: assembler.resolver)
                        .environment(\.resolver, assembler.resolver)
                }
            }
            .onChange(of: authManager?.sessionID) { _, _ in
                signedOutCoordinator = Coordinator(root: MainPath.signedOut)
            }
            .onOpenURL { _ = GIDSignIn.sharedInstance.handle($0) }
            .debugMenu(resolver: assembler.resolver)
            .task(id: shouldSyncVisits) {
                guard shouldSyncVisits else { return }
                await visitSyncService?.run()
            }
            .task(id: authManager?.sessionID) {
                guard authManager?.isSignedIn == true else { return }
                await assembler.resolver.profileService().restoreAnalyticsIdentity()
            }
            .onChange(of: scenePhase, initial: true) { previous, phase in
                if phase == .active { analytics?.capture(.foreground) }
                if phase == .background, previous != .background { analytics?.capture(.background) }
                guard phase == .background else { return }
                Task { await backgroundSyncScheduler?.appDidEnterBackground() }
            }
        }
        .backgroundTask(.appRefresh(BackgroundVisitSyncScheduler.refreshTaskIdentifier)) { [backgroundSyncScheduler] in
            await backgroundSyncScheduler?.performRefresh()
        }
    }
}

private extension RuleTheWorldApp {
    static func isCompromised(_ service: DeviceIntegrityService?) -> Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return service?.isCompromised == true
        #endif
    }
}

private extension ProcessInfo {
    static var isRunningTests: Bool {
        processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
