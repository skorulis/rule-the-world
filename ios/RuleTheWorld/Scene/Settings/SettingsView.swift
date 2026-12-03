import ASKCoordinator
import SwiftUI

struct SettingsView: View {
    @Environment(\.coordinator) private var coordinator

    var body: some View {
        StandardListLayout("Settings") {
            Section {
                Button("Notifications") {
                    coordinator?.push(MainPath.notificationSettings)
                }
                .buttonStyle(SubtleButtonStyle(fillsWidth: true))
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            Section {
                Button("Delete account", role: .destructive) {
                    coordinator?.push(MainPath.deleteAccount)
                }
                .buttonStyle(SubtleButtonStyle(fillsWidth: true))
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            Section {
                Button("Privacy Policy") {
                    coordinator?.push(MainPath.privacyPolicy)
                }
                .buttonStyle(SubtleButtonStyle(fillsWidth: true))
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
    }
}

#Preview {
    SettingsView()
}
