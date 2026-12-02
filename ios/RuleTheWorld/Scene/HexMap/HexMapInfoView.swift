import SwiftUI

struct HexMapInfoView: View {
    @State private var mode: HexMapMode

    init(initialMode: HexMapMode) {
        _mode = State(initialValue: initialMode)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Mode", selection: $mode) {
                    ForEach(HexMapMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Text(mode.legendDescription)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                ForEach(mode.legendEntries) { entry in
                    HStack(alignment: .top, spacing: 12) {
                        HexBadge(color: entry.color, size: .small) { _ in }
                            .scaleEffect(0.5)
                            .frame(width: 20, height: 23)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.title)
                                .font(.headline)
                            Text(entry.description)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding()
        }
        .navigationTitle("Map legend")
    }
}

private struct LegendEntry: Identifiable {
    let color: Color
    let title: String
    let description: String

    var id: String { title }
}

private extension HexMapMode {
    var legendDescription: String {
        switch self {
        case .territory:
            return "Territory shows who controls each tile. Claim tiles by visiting them; "
                + "taller plateaus mean a bigger winning margin."
        case .exploration:
            return "Exploration shows only your own travels. "
                + "Every tile you've visited appears here, rising taller the more days you visit."
        }
    }

    var legendEntries: [LegendEntry] {
        switch self {
        case .territory:
            return [
                LegendEntry(
                    color: .blue, title: "Yours",
                    description: "Territory you control."
                ),
                LegendEntry(
                    color: .green, title: "Visited today",
                    description: "Any tile you visited today shows green, whatever its state."
                ),
                LegendEntry(
                    color: .purple, title: "Contested",
                    description: "You claimed this tile, but a rival currently outscores you."
                ),
                LegendEntry(
                    color: .red, title: "Rival territory",
                    description: "Controlled by another player."
                ),
                LegendEntry(
                    color: .cyan, title: "Partially visited",
                    description: "You've been here, but not enough to claim it. Visit again to score."
                ),
                LegendEntry(
                    color: .mint, title: "Explored",
                    description: "You hold score here from power-ups without a physical visit."
                ),
            ]
        case .exploration:
            return [
                LegendEntry(
                    color: .blue, title: "Visited",
                    description: "A tile you've visited. Taller means more visit days."
                ),
                LegendEntry(
                    color: .green, title: "Visited today",
                    description: "A tile you visited today."
                ),
            ]
        }
    }
}

#Preview {
    NavigationStack {
        HexMapInfoView(initialMode: .territory)
    }
}
