import Knit
import SwiftUI

struct ShopView: View {
    @State var model: ShopViewModel
    @State private var oddsBox: LootBoxDefinition?
    @State private var reveal: RewardRevealPhase?

    /// Minimum time the "opening" animation plays so it reads as a reveal
    /// even when the server responds instantly.
    private static let minimumOpening: Duration = .seconds(0.9)

    var body: some View {
        StandardListLayout("Shop") {
            coins
            if let errorMessage = model.errorMessage {
                Text(errorMessage).font(.footnote).foregroundStyle(.secondary)
            }
            boxes
        }
        .task { await model.load() }
        .overlay {
            if reveal != nil {
                RewardRevealView(
                    phase: reveal ?? .opening,
                    accent: model.openedBox?.topRarity.color ?? .purple,
                    box: model.openedBox.map { Image($0.box.imageName) } ?? Image("ChestCommon"),
                    openBox: model.openedBox.map { Image($0.box.openImageName) },
                    onDone: {
                        withAnimation {
                            reveal = nil
                            model.openedBox = nil
                        }
                    },
                    card: {
                        if let openedBox = model.openedBox {
                            LootBoxRewardFan(openedBox: openedBox)
                        }
                    }
                )
                .transition(.opacity)
            }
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
            open(box)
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

    private func open(_ box: LootBoxDefinition) {
        withAnimation { reveal = .opening }
        Task {
            let started = Date.now
            await model.purchase(box: box, count: 1)
            guard model.openedBox != nil else {
                withAnimation { reveal = nil }
                return
            }
            let remaining = Self.minimumOpening - .seconds(started.distance(to: .now))
            if remaining > .zero {
                try? await Task.sleep(for: remaining)
            }
            withAnimation { reveal = .revealed }
        }
    }
}

/// Staggered fan of the power-ups won from a loot box. Each card pops in
/// after the previous one so multi-reward boxes get a beat per reward.
private struct LootBoxRewardFan: View {
    let openedBox: ShopViewModel.OpenedBox
    @State private var shown = 0

    private var headline: String {
        openedBox.rewards.count > 1 ? "New power-ups unlocked!" : "New power-up unlocked!"
    }

    var body: some View {
        VStack(spacing: 20) {
            Text(headline)
                .font(.system(.title2, design: .rounded, weight: .heavy))
                .foregroundStyle(openedBox.topRarity.color)
            HStack(alignment: .top, spacing: 16) {
                ForEach(Array(openedBox.rewards.enumerated()), id: \.offset) { index, reward in
                    rewardCard(reward, featured: openedBox.rewards.count > 1 && index == openedBox.rewards.count / 2)
                        .scaleEffect(shown > index ? 1 : 0.3)
                        .rotationEffect(.degrees(shown > index ? 0 : -15))
                        .opacity(shown > index ? 1 : 0)
                }
            }
        }
        .multilineTextAlignment(.center)
        .onAppear {
            for index in openedBox.rewards.indices {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6).delay(Double(index) * 0.15)) {
                    shown = index + 1
                }
            }
        }
    }

    private func rewardCard(_ reward: PowerUpDefinition, featured: Bool) -> some View {
        VStack(spacing: 10) {
            PowerUpIcon(type: reward.type, rarity: reward.rarity, size: featured ? 96 : 72)
            Text(reward.displayName)
                .font(featured ? .headline : .subheadline.weight(.semibold))
                .foregroundStyle(reward.rarity.color)
            Text(reward.formattedDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: 110)
        .offset(y: featured ? -10 : 0)
    }
}

#Preview {
    let assembler = RuleTheWorldAssembly.testing()
    ShopView(model: assembler.resolver.shopViewModel())
}
