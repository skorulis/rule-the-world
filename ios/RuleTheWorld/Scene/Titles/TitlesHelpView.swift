import SwiftUI

// swiftlint:disable line_length
struct TitlesHelpView: View {
    var body: some View {
        List {
            Section {
                Label {
                    Text("Titles are awarded for your activity in each region — the world, countries, states, and suburbs. Exploring and claiming tiles earns you higher ranks.")
                } icon: {
                    Image(systemName: "crown")
                }
                Label {
                    Text("Each title has requirements such as minimum tiles visited and owned. Tap a title to see every rank in its region, from highest to lowest.")
                } icon: {
                    Image(systemName: "list.bullet")
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            Section("Limited titles") {
                Label {
                    Text("Some titles only allow a limited number of holders, either a fixed count or a percentage of a region's visitors. Meeting the requirements doesn't guarantee the title — you also have to outrank the competition.")
                } icon: {
                    Image(systemName: "person.3")
                }
            }
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            Section("Stipends") {
                Label {
                    Text("Titles marked with a coin grant a daily stipend. The higher the title, the bigger the payout.")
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
        .navigationTitle("About titles")
        .navigationBarTitleDisplayMode(.inline)
    }
}
// swiftlint:enable line_length
