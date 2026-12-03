import SwiftUI

struct HexVisitLogListView: View {
    @State var model: HexVisitLogListViewModel
    @State private var confirmClear = false

    var body: some View {
        List {
            if let errorMessage = model.errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
            }
            ForEach(model.entries, id: \.id) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.timestamp.formatted(date: .abbreviated, time: .standard))
                        .font(.headline)
                    Text("Tile \(entry.cell.description)")
                        .font(.caption)
                        .monospaced()
                    Text(detailLine(entry))
                        .font(.caption)
                        .monospaced()
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            }
        }
        .listStyle(.plain)
        .navigationTitle("Visit Log")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Clear", role: .destructive) {
                    confirmClear = true
                }
                .disabled(model.syncedCount == 0)
                .accessibilityIdentifier("clearVisits")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await model.sync() }
                } label: {
                    HStack {
                        if model.isSyncing {
                            ProgressView()
                        }
                        Text("Sync (\(model.pendingCount))")
                    }
                }
                .disabled(model.isSyncing || model.pendingCount == 0)
                .accessibilityIdentifier("syncVisits")
            }
        }
        .confirmationDialog(
            "Clear synced visits?",
            isPresented: $confirmClear,
            titleVisibility: .visible
        ) {
            Button("Clear \(model.syncedCount) synced visit(s)", role: .destructive) {
                Task { await model.clearSynced() }
            }
        } message: {
            Text("Pending visits that haven't synced yet are kept.")
        }
        .overlay {
            if model.entries.isEmpty {
                ContentUnavailableView("No visits yet", systemImage: "hexagon")
            }
        }
        .task { await model.observeEntries() }
        .refreshable { await model.load() }
    }

    private func detailLine(_ entry: HexVisitLog) -> String {
        let speedText = entry.speed.map { String(format: "%.1f km/h", $0 * 3.6) } ?? "—"
        return String(
            format: "%.5f, %.5f  %@  %@  Troops %.2f  ×%ld",
            entry.latitude,
            entry.longitude,
            speedText,
            entry.locationType.rawValue.capitalized,
            entry.score,
            entry.count
        )
    }
}
