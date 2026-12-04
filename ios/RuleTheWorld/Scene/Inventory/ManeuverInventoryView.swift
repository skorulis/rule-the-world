import SwiftUI

struct ManeuverInventoryView: View {
    @State var model: ManeuverInventoryViewModel

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(model.items) { item in
                    ManeuverCard(item: item)
                }
            }
            .padding()
        }
        .overlay {
            if model.items.isEmpty {
                ContentUnavailableView(
                    "No maneuvers",
                    systemImage: "arrow.triangle.swap",
                    description: Text("Maneuvers you collect will appear here.")
                )
            }
        }
        .navigationTitle("Maneuvers")
        .task { await model.load() }
    }
}
