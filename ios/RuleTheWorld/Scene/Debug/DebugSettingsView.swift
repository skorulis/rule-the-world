import SwiftUI

struct DebugSettingsView: View {
    @State var model: DebugSettingsViewModel
    let showNotifications: (_ queued: Bool) -> Void

    var body: some View {
        Form {
            Picker("Network endpoint", selection: $model.endpoint) {
                ForEach(NetworkEndpoint.allCases) { endpoint in
                    Text(endpoint.title).tag(endpoint)
                }
            }
            Section {
                Button(model.isAddingVisits ? "Adding visits…" : "Add 5 Nearby Visits") {
                    Task { await model.addNearbyVisits() }
                }
                .disabled(!model.canAddVisits)
                if let visitMessage = model.visitMessage {
                    Text(visitMessage)
                }
            } header: {
                Text("Simulated Visits")
            } footer: {
                Text(!model.hasLocation
                     ? "Waiting for a location. Set a simulated location if using the Simulator."
                     // swiftlint:disable:next line_length
                     : "Adds visits in five random tiles within 500 metres over the last five minutes. Daily scoring limits still apply.")
            }
            Section("Notifications") {
                Button("Show Notification") { showNotifications(false) }
                Button("Queue Three Notifications") { showNotifications(true) }
                Button(model.isSendingPush ? "Sending push…" : "Send Server Test Push") {
                    Task { await model.sendTestPush() }
                }
                .disabled(model.isSendingPush)
                if let pushMessage = model.pushMessage {
                    Text(pushMessage)
                }
            }
            .disabled(!model.canShowNotifications)
            #if DEBUG
            Section {
                Button(model.isResettingTutorial ? "Resetting tutorial…" : "Reset Tutorial Quests") {
                    Task { await model.resetTutorialQuests() }
                }
                .disabled(model.isResettingTutorial)
                if let message = model.tutorialMessage {
                    Text(message)
                }
            } header: {
                Text("Tutorial")
            } footer: {
                Text("Development server only. Clears completions, keeping lifetime visits and coins unchanged.")
            }
            #endif
            Section("Money") {
                Button(model.isAddingMoney ? "Adding money…" : "Add 1,000 Coins") {
                    Task { await model.addMoney() }
                }
                .disabled(model.isAddingMoney)
                if let moneyMessage = model.moneyMessage {
                    Text(moneyMessage)
                }
            }
        }
        .navigationTitle("Debug Settings")
        .alert("Restart Required", isPresented: $model.showRestartAlert) {
            Button("Quit App", role: .destructive) {
                exit(0)
            }
            Button("Later", role: .cancel) {}
        } message: {
            Text("The endpoint change will take effect next time the app launches.")
        }
    }
}
