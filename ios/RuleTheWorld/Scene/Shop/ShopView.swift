import Knit
import SwiftUI

struct ShopView: View {
    @State var model: ShopViewModel
    @State private var oddsBox: LootBoxDefinition?

    var body: some View {
        StandardListLayout("Shop") {
            coins
            if let errorMessage = model.errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(.secondary)
            }
            boxes
        }
        .task { await model.load() }
        .alert(
            "Loot box opened",
            isPresented: Binding(
                get: { model.openedBox != nil },
                set: { if !$0 { model.openedBox = nil } }
            ),
            presenting: model.openedBox
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { box in
            Text(box.summary)
        }
        .alert(
            "Drop rates",
            isPresented: Binding(
                get: { oddsBox != nil },
                set: { if !$0 { oddsBox = nil } }
            ),
            presenting: oddsBox
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { box in
            Text(box.oddsSummary)
        }
    }

    private var coins: some View {
        ScrollBanner {
            HStack(spacing: 10) {
                Image("Coin")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
                Text("Coins")
                Spacer()
                Text((model.coins ?? 0).formatted())
                    .monospacedDigit()
            }
            .font(.system(.title3, design: .rounded, weight: .heavy))
            .foregroundStyle(Color(red: 0.25, green: 0.12, blue: 0.04))
        }
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private var boxes: some View {
        ForEach(model.boxes) { box in
            HStack(alignment: .top, spacing: 12) {
                Image(box.imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(box.name)
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                        .foregroundStyle(box.rarity.color)
                    Text("Contains \(box.rewardCount) random power-up\(box.rewardCount == 1 ? "" : "s")")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    buyButton(box: box)
                }
            }
            .overlay(alignment: .topTrailing) {
                Button {
                    oddsBox = box
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(4)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Drop rates for \(box.name)")
            }
            .parchmentCell(rarity: box.rarity)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }
    }

    private func buyButton(box: LootBoxDefinition) -> some View {
        Button {
            Task { await model.purchase(box: box, count: 1) }
        } label: {
            HStack(spacing: 4) {
                Text("Buy · \(box.cost.formatted())")
                Image("Coin")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 18)
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(GoldButtonStyle(size: .compact, fillsWidth: true))
        .disabled(model.isPurchasing || !model.canAfford(box, count: 1))
    }
}

#Preview {
    let assembler = RuleTheWorldAssembly.testing()
    ShopView(model: assembler.resolver.shopViewModel())
}
