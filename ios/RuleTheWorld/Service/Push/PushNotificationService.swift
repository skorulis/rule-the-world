import ASKCore
import Foundation
import Observation
import OSLog
import UIKit
import UserNotifications

extension Notification.Name {
    /// Posted by `AppDelegate` with the APNs device token `Data` as the object.
    static let apnsDeviceTokenReceived = Notification.Name("apnsDeviceTokenReceived")
    /// Posted by `AppDelegate` when a remote notification arrives while the app is
    /// foregrounded, with `title`/`body` strings in `userInfo`.
    static let remoteNotificationReceived = Notification.Name("remoteNotificationReceived")
}

@Observable
@MainActor
final class PushNotificationService {
    /// Device-level flag recording that the user has answered the notification prompt
    /// (granted, denied, or skipped). Device-level because the permission itself is.
    private static let askedKey = "push-permission-asked"
    /// Server-level opt-out: when false the backend stores the token as disabled and
    /// won't send pushes to it. Defaults to true.
    private static let enabledKey = "push-notifications-enabled"
    private static let logger = Logger(subsystem: "RuleTheWorld", category: "PushNotifications")

    private let service: AuthenticatedService
    private let tokenStore: AuthTokenStore
    private let keyValueStore: PKeyValueStore
    private let notificationService: NotificationService
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var cachedToken: String?
    /// Mirrored from the key-value store so `shouldAsk` participates in observation.
    private var asked = false
    /// Server-level opt-out mirrored from the key-value store for observation.
    private(set) var pushEnabled = true

    private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined

    var shouldAsk: Bool {
        authorizationStatus == .notDetermined && !asked
    }

    var notificationsEnabled: Bool {
        authorizationStatus == .authorized || authorizationStatus == .provisional
            || authorizationStatus == .ephemeral
    }

    static var environment: String {
        #if DEBUG
        return "development"
        #else
        return "production"
        #endif
    }

    init(
        service: AuthenticatedService,
        tokenStore: AuthTokenStore,
        keyValueStore: PKeyValueStore,
        notificationService: NotificationService
    ) {
        self.service = service
        self.tokenStore = tokenStore
        self.keyValueStore = keyValueStore
        self.notificationService = notificationService
        self.asked = keyValueStore.string(forKey: Self.askedKey) != nil
        self.pushEnabled = keyValueStore.string(forKey: Self.enabledKey) != "false"
        observers = [
            NotificationCenter.default.addObserver(
                forName: .apnsDeviceTokenReceived, object: nil, queue: .main
            ) { [weak self] notification in
                MainActor.assumeIsolated {
                    guard let data = notification.object as? Data else { return }
                    self?.handleDeviceToken(data)
                }
            },
            NotificationCenter.default.addObserver(
                forName: .remoteNotificationReceived, object: nil, queue: .main
            ) { [weak self] notification in
                MainActor.assumeIsolated {
                    self?.handleRemoteNotification(notification)
                }
            },
        ]
        Task { await self.refreshStatus() }
    }

    func refreshStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
        if notificationsEnabled {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    func requestAuthorization() async {
        let granted = (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .badge, .sound])) ?? false
        markAsked()
        await refreshStatus()
        if granted {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    /// "Not now": proceed without prompting and don't ask again on later launches.
    func skip() {
        markAsked()
    }

    /// Server-level opt-in/out. Persists the choice and syncs it to the backend with
    /// the current device token (or on the next token upload if none has arrived yet).
    func setPushEnabled(_ enabled: Bool) {
        pushEnabled = enabled
        keyValueStore.set(enabled ? "true" : "false", forKey: Self.enabledKey)
        uploadCachedToken()
    }

    /// Called when an account finishes signing in so a token received earlier can be uploaded.
    func accountDidSignIn() {
        Task { await refreshStatus() }
        uploadCachedToken()
    }

    /// Removes the server-side token for this device during logout.
    /// The auth token must be captured before `AuthTokenStore` is cleared.
    func unregister() {
        UIApplication.shared.unregisterForRemoteNotifications()
        guard let token = cachedToken, let authToken = tokenStore.token else {
            cachedToken = nil
            return
        }
        cachedToken = nil
        Task {
            do {
                try await service.unregisterDeviceToken(token: token, authToken: authToken)
            } catch {
                Self.logger.error("Failed to unregister device token: \(error)")
            }
        }
    }

    private func markAsked() {
        asked = true
        keyValueStore.set("true", forKey: Self.askedKey)
    }

    /// Presents a foregrounded push through the in-app notification UI.
    private func handleRemoteNotification(_ notification: Notification) {
        let userInfo = notification.userInfo ?? [:]
        let title = userInfo["title"] as? String ?? ""
        let body = userInfo["body"] as? String ?? ""
        guard !title.isEmpty || !body.isEmpty else { return }
        notificationService.show(AppNotification(title: title.isEmpty ? "Rule the World" : title, message: body))
    }

    private func handleDeviceToken(_ data: Data) {
        cachedToken = data.map { String(format: "%02x", $0) }.joined()
        uploadCachedToken()
    }

    private func uploadCachedToken() {
        guard let token = cachedToken, tokenStore.token != nil else { return }
        let environment = Self.environment
        let enabled = pushEnabled
        Task {
            do {
                try await service.registerDeviceToken(token: token, environment: environment, enabled: enabled)
            } catch {
                Self.logger.error("Failed to register device token: \(error)")
            }
        }
    }
}
