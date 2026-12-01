import Foundation
import OSLog
import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        NotificationCenter.default.post(name: .apnsDeviceTokenReceived, object: deviceToken)
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Logger().error("Failed to register for remote notifications: \(error)")
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    /// Foreground pushes are reposted so the app shows them with its own
    /// notification UI instead of the system banner.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let aps = notification.request.content.userInfo["aps"] as? [String: Any]
        let alert = aps?["alert"]
        var title: String?
        var body: String?
        if let alert = alert as? [String: Any] {
            title = alert["title"] as? String
            body = alert["body"] as? String
        } else if let alert = alert as? String {
            body = alert
        }
        NotificationCenter.default.post(
            name: .remoteNotificationReceived,
            object: nil,
            userInfo: ["title": title ?? "", "body": body ?? ""]
        )
        return []
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {}
}
