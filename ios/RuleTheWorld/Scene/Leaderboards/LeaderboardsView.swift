import SwiftUI

struct LeaderboardsView: View {
    @State var model: LeaderboardsViewModel

    var body: some View {
        StandardListLayout("Leaderboards") {
            Section {
                ParchmentTabView(
                    tabs: LeaderboardMetric.allCases, selection: $model.selectedMetric, title: \.title
                ) {
                    VStack(spacing: 16) {
                        if let board = model.selectedBoard {
                            boardContent(board)
                        } else if model.isLoading || !model.hasLoaded {
                            ProgressView("Loading leaderboards…")
                                .frame(maxWidth: .infinity)
                        }
                        if let message = model.message {
                            Text(message)
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                            Button("Retry") { Task { await model.load() } }
                                .buttonStyle(GoldButtonStyle())
                                .disabled(model.isLoading)
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
            }
        }
        .task { await model.load() }
        .refreshable { await model.load() }
    }

    @ViewBuilder
    private func boardContent(_ board: GlobalLeaderboards.Board) -> some View {
        Text("Your position")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
        if let player = board.currentPlayer {
            leaderboardRow(player, isCurrentPlayer: true)
        } else {
            Text("Your position is unavailable. Pull to refresh.")
                .font(.footnote)
        }
        Divider()
        Text("Global top 50")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
        if board.leaders.isEmpty {
            Text("No players yet.")
        } else {
            ForEach(board.leaders) { entry in
                leaderboardRow(entry, isCurrentPlayer: entry.userId == board.currentPlayer?.userId)
                if entry.id != board.leaders.last?.id {
                    Divider()
                }
            }
        }
        Text(model.selectedMetric == .troops
             ? "Troops are shown rounded down. Positions use full troop totals; exact ties share a rank."
             : "Lifetime coins earned, including stipends and quest rewards. Spending doesn't lower your total.")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    private func leaderboardRow(_ entry: GlobalLeaderboards.Entry, isCurrentPlayer: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("#\(entry.rank.formatted())")
                .font(.system(.headline, design: .rounded, weight: .heavy))
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.name)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                if isCurrentPlayer {
                    Text("You")
                        .font(.caption.bold())
                }
            }
            Spacer(minLength: 4)
            Text(entry.formattedValue)
                .font(.system(.headline, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .fixedSize()
        }
        .padding(8)
        .background(isCurrentPlayer ? Color.yellow.opacity(0.2) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "Rank \(entry.rank), \(entry.name)\(isCurrentPlayer ? ", you" : ""), "
            + "\(entry.formattedValue) \(model.selectedMetric.title)"
        )
    }
}
