import SwiftUI

struct StatsView: View {
    @State var model: StatsViewModel

    private let ink = Color(red: 0.18, green: 0.1, blue: 0.06)
    private let subheaderInk = Color(red: 0.42, green: 0.27, blue: 0.16)

    var body: some View {
        StandardListLayout("Stats") {
            Section {
                TitledParchmentPanel("Your stats") {
                    VStack(spacing: 8) {
                        row("Member since", value: memberSince)
                        row("Days played", value: model.stats?.daysPlayed)
                        row("Current streak", value: model.stats?.currentStreak, unit: "days")
                        row("Total visits", value: model.stats?.totalVisits)
                        row("Troops", value: model.stats?.troops?.rounded(.down).formatted())
                        row("Coins earned", value: model.stats?.coinsEarned)
                        row("Stipend coins earned", value: model.stats?.stipendCoinsEarned)
                        row("Boxes purchased", value: model.stats?.boxesPurchased)
                        regionsRow
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
            Section {
                TitledParchmentPanel("World") {
                    VStack(spacing: 8) {
                        row("Total players", value: model.stats?.totalPlayers)
                        row("Total troops", value: model.stats?.totalTroops?.rounded(.down).formatted())
                        row("Tiles visited", value: model.stats?.totalTilesVisited)
                        worldExploredRow
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .overlay {
            if model.stats == nil {
                ParchmentPanel {
                    if model.isLoading || (!model.hasLoaded && model.message == nil) {
                        ProgressView("Loading stats…")
                            .frame(maxWidth: .infinity)
                    } else if let message = model.message {
                        ContentUnavailableView {
                            Label("Unable to load stats", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(message)
                        } actions: {
                            Button("Retry") { Task { await model.load() } }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(Color(red: 0.3, green: 0.15, blue: 0.08))
                .environment(\.colorScheme, .light)
                .padding(20)
            }
        }
        .task { await model.load() }
        .refreshable { await model.load() }
    }

    private var worldExploredRow: some View {
        let totalTiles = 33_897_029_882
        let visited = model.stats?.totalTilesVisited
        let percentage = visited.map {
            (Double($0) / Double(totalTiles)).formatted(.percent.precision(.fractionLength(2...10)))
        } ?? "—"

        return row("World explored", text: percentage)
    }

    private var memberSince: String? {
        model.stats?.memberSince?.formatted(date: .abbreviated, time: .omitted)
    }

    @ViewBuilder
    private var regionsRow: some View {
        if let regions = model.stats?.regionsVisited {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text("Regions visited")
                        .font(.system(.headline, design: .rounded, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Rectangle()
                        .fill(subheaderInk.opacity(0.4))
                        .frame(height: 1)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(subheaderInk)
                row("Suburbs", value: regions.suburb)
                row("States", value: regions.state)
                row("Countries", value: regions.country)
            }
        }
    }

    private func row(_ title: LocalizedStringKey, value: Int?, unit: String? = nil) -> some View {
        row(title, text: value.map { number in
            unit.map { "\(number.formatted()) \($0)" } ?? number.formatted()
        } ?? "—")
    }

    private func row(_ title: LocalizedStringKey, text: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .heavy))
            Spacer(minLength: 12)
            Text(text)
                .font(.system(.title3, design: .rounded, weight: .semibold))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .foregroundStyle(ink)
        .accessibilityElement(children: .combine)
    }
}

private extension StatsView {
    func row(_ title: LocalizedStringKey, value: String?) -> some View {
        row(title, text: value ?? "—")
    }
}
