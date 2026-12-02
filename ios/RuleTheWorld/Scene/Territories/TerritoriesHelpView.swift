import SwiftUI

// swiftlint:disable line_length
struct TerritoriesHelpView: View {
    var body: some View {
        List {
            Section {
                Label {
                    Text("Territories are regions where you earn a rank — the world, countries, states, and suburbs. Exploring and claiming tiles earns you higher ranks in each territory.")
                } icon: {
                    Image(systemName: "crown")
                }
                Label {
                    Text("Each rank has requirements such as minimum tiles visited and owned. Tap a territory to see every rank in it, from highest to lowest.")
                } icon: {
                    Image(systemName: "list.bullet")
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            Section("Limited ranks") {
                Label {
                    Text("Some ranks only allow a limited number of holders, either a fixed count or a percentage of a territory's visitors. Meeting the requirements doesn't guarantee the rank — you also have to outrank the competition.")
                } icon: {
                    Image(systemName: "person.3")
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            Section("Stipends") {
                Label {
                    Text("Ranks marked with a coin grant a daily stipend. The higher your rank in a territory, the bigger the payout.")
                } icon: {
                    Image("Coin")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 32, height: 32)
                }
                .font(.title3)
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
        .listStyle(.plain)
        .navigationTitle("About territories")
        .navigationBarTitleDisplayMode(.inline)
    }
}
// swiftlint:enable line_length
