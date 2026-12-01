import Knit
import SwiftUI
import UIKit

/// Notification preferences page pushed from Profile. The toggle controls the
/// server-level opt-out stored on the device token; the system permission itself
/// can only be changed in Settings, which is surfaced separately when denied.
struct NotificationSettingsView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    let pushService: PushNotificationService

    private let ink = Color(red: 0.2, green: 0.09, blue: 0.03)
    private let gold = Color(red: 0.52, green: 0.33, blue: 0.02)

    private var isDenied: Bool {
        pushService.authorizationStatus == .denied
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { pushService.notificationsEnabled && pushService.pushEnabled },
            set: { enable in
                pushService.setPushEnabled(enable)
                if enable, pushService.authorizationStatus == .notDetermined {
                    Task { await pushService.requestAuthorization() }
                }
            }
        )
    }

    private var statusDescription: String {
        if isDenied {
            return "Notifications are turned off for Rule the World. Open Settings to turn them back on."
        } else if !pushService.pushEnabled {
            return "Notifications are paused. Turn them back on to hear when your territory "
                + "is challenged or new quests arrive."
        } else {
            return "You'll hear when your territory is challenged, rivals take your tiles, or new quests arrive."
        }
    }

    var body: some View {
        StandardListLayout("Notifications") {
            Section {
                TitledParchmentPanel("Push notifications") {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Allow notifications", isOn: enabledBinding)
                            .tint(gold)
                            .disabled(isDenied)
                        Text(statusDescription)
                            .font(.footnote)
                            .foregroundStyle(ink.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                        if isDenied {
                            Button("Open Settings") { openSystemSettings() }
                                .buttonStyle(GoldButtonStyle(fillsWidth: true))
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .font(.system(.body, design: .serif, weight: .medium))
        .foregroundStyle(ink)
        .task { await pushService.refreshStatus() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await pushService.refreshStatus() }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}

#Preview {
    let assembler = RuleTheWorldAssembly.testing()
    NotificationSettingsView(pushService: assembler.resolver.pushNotificationService())
}
