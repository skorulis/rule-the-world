import ASKCoordinator
import SwiftUI

struct TerritoriesView: View {
    @Environment(\.coordinator) private var coordinator
    @State var model: TerritoriesViewModel
    @State private var isHelpPresented = false

    var body: some View {
        StandardListLayout("Territories") {
            if let message = model.message, !model.items.isEmpty {
                Section {
                    Text(message).foregroundStyle(.secondary)
                    Button("Retry") { Task { await model.load() } }
                        .disabled(model.isLoading)
                }
            }
            ForEach(rarityGroups, id: \.rarity) { group in
                Section {
                    ForEach(group.items) { item in
                        Button {
                            coordinator?.push(MainPath.territoryRanks(item))
                        } label: {
                            TerritoryCell(item: item)
                        }
                        .buttonStyle(.plain)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    }
                } header: {
                    if let rarity = group.rarity {
                        RaritySectionHeader(rarity: rarity)
                            .textCase(nil)
                    }
                }
            }
        } headerActions: {
            Button {
                isHelpPresented = true
            } label: {
                Label("Help", systemImage: "questionmark.circle")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 1, green: 0.96, blue: 0.84))
                    .frame(width: 56, height: 56)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .overlay {
            if model.items.isEmpty {
                ParchmentPanel {
                    if model.isLoading || (!model.hasLoaded && model.message == nil) {
                        ProgressView("Loading territories…")
                            .frame(maxWidth: .infinity)
                    } else if let message = model.message {
                        ContentUnavailableView {
                            Label("Unable to load territories", systemImage: "exclamationmark.triangle")
                        } description: {
                            Text(message)
                        } actions: {
                            Button("Retry") { Task { await model.load() } }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ContentUnavailableView(
                            "No territories yet",
                            systemImage: "crown",
                            description: Text("Territories where you earn a rank will appear here.")
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tint(Color(red: 0.3, green: 0.15, blue: 0.08))
                .environment(\.colorScheme, .light)
                .padding(20)
            }
        }
        .sheet(isPresented: $isHelpPresented) {
            NavigationStack {
                TerritoriesHelpView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { isHelpPresented = false }
                        }
                    }
            }
            .preferredColorScheme(.light)
        }
        .task { await model.load() }
        .refreshable { await model.load() }
    }

    private var rarityGroups: [(rarity: Rarity?, items: [TerritoriesViewModel.Item])] {
        Dictionary(grouping: model.items, by: \.rarity)
            .sorted { a, b in
                guard let left = a.key else { return false }
                guard let right = b.key else { return true }
                return left > right
            }
            .map { (rarity: $0.key, items: $0.value) }
    }
}
