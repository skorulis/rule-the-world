import SwiftUI

struct TerritoryCell: View {
    let item: TerritoriesViewModel.Item

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            if let icon = item.icon {
                RankIcon(name: icon, rarity: item.rarity, size: 64)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(item.name).font(.title3.bold())
                values
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(statsAccessibilityLabel)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote).foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .rarityParchmentPanel(rarity: item.rarity)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var values: some View {
        HStack(spacing: 10) {
            if let visited = item.visited {
                HexNumber(visited, color: .hexVisited, size: .small)
            }
            if let owned = item.owned {
                HexNumber(owned, color: .hexOwned, size: .small)
            }
            if let stipend = item.stipend, stipend > 0 {
                IconText(icon: "Coin", text: "+\(stipend.formatted())")
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
        }
    }

    private var statsAccessibilityLabel: String {
        var parts: [String] = []
        if let visited = item.visited, let owned = item.owned {
            parts.append("\(visited.formatted()) tiles visited, \(owned.formatted()) tiles owned")
        }
        if let stipend = item.stipend {
            parts.append("daily stipend of \(stipend.formatted()) coins")
        }
        return parts.joined(separator: ", ")
    }
}

#Preview("All rank rarities") {
    ScrollView {
        VStack(spacing: 16) {
            ForEach(Rarity.allCases, id: \.self) { rarity in
                TerritoryCell(item: TerritoriesViewModel.Item(
                    id: rarity.rawValue, number: 1, type: "suburb", ranks: [],
                    name: "\(rarity.displayName) Councillor of the Northern Territories",
                    icon: "RankCouncillor", rarity: rarity,
                    regionName: "Northern Territories", detail: nil, visited: 23, owned: 17, stipend: 9
                ))
            }
            TerritoryCell(item: TerritoriesViewModel.Item(
                id: "unknown", number: 12, type: "global", ranks: [],
                name: "Rank #12", icon: nil, rarity: nil,
                regionName: "World", detail: nil, visited: 6, owned: 6, stipend: nil
            ))
        }
        .padding(20)
    }
    .background(Color(red: 0.2, green: 0.12, blue: 0.13))
    .environment(\.colorScheme, .light)
}

#Preview {
    List {
        ForEach([
            TerritoriesViewModel.Item(
                id: "suburb:1", number: 3, type: "suburb", ranks: [],
                name: "Sydney Councillor", icon: "RankCouncillor", rarity: .epic,
                regionName: "Sydney", detail: nil, visited: 23, owned: 17, stipend: 9
            ),
            TerritoriesViewModel.Item(
                id: "country:au", number: 7, type: "country", ranks: [],
                name: "Australian Yeoman", icon: "RankYeoman", rarity: .common,
                regionName: "Australia", detail: nil, visited: 23, owned: 17, stipend: 15
            ),
            TerritoriesViewModel.Item(
                id: "global:1", number: 12, type: "global", ranks: [],
                name: "American Crofter", icon: "RankCrofter", rarity: nil,
                regionName: "World", detail: nil, visited: 6, owned: 6, stipend: nil
            ),
        ]) { item in
            TerritoryCell(item: item)
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
        }
    }
    .listStyle(.plain)
    .scrollContentBackground(.hidden)
    .background(Color(red: 0.2, green: 0.12, blue: 0.13))
    .environment(\.colorScheme, .light)
}
