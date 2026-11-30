import SwiftUI

struct DailyQuestCard: View {
    let quest: DailyQuest
    let canClaim: Bool
    let isClaiming: Bool
    var onClaim: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: quest.claimed ? "checkmark.seal.fill" : "map.fill")
                    .font(.largeTitle)
                    .foregroundStyle(quest.rarity.color.gradient)
                    .shadow(color: quest.rarity.color.opacity(0.35), radius: 6)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(quest.rarity.displayName.uppercased())
                        .font(.caption.bold())
                        .foregroundStyle(quest.rarity.color)
                    Text(quest.title)
                        .font(.system(.title3, design: .rounded, weight: .heavy))
                }
                Spacer(minLength: 0)
            }
            ProgressView(value: quest.fraction)
                .tint(quest.rarity.color)
                .animation(reduceMotion ? nil : .spring(response: 0.4), value: quest.displayedProgress)
                .accessibilityLabel(quest.title)
                .accessibilityValue("\(quest.displayedProgress) of \(quest.value) tiles")
            HStack {
                Text("\(quest.displayedProgress.formatted()) / \(quest.value.formatted())")
                    .monospacedDigit()
                Spacer()
                Image("Coin")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text("\(quest.coinReward.formatted()) coins").bold()
            }
            if quest.claimed {
                Label("Reward claimed", systemImage: "checkmark.circle.fill")
                    .font(.headline)
            } else {
                Button(isClaiming ? "Claiming…" : quest.completed ? "Claim reward" : "Keep exploring", action: onClaim)
                    .buttonStyle(GoldButtonStyle(fillsWidth: true))
                    .disabled(!canClaim || !quest.completed)
            }
        }
        .parchmentCell(rarity: quest.rarity)
    }
}

#Preview("Ready to claim") {
    DailyQuestCard(
        quest: DailyQuest(id: "preview", catalogId: 1, type: .visitTiles, rarity: .rare,
                          value: 15, coinReward: 75, progress: 15, completed: true, claimed: false),
        canClaim: true, isClaiming: false, onClaim: {}
    )
    .padding()
}

#Preview("New tiles") {
    DailyQuestCard(
        quest: DailyQuest(id: "preview", catalogId: 6, type: .visitNewTiles, rarity: .epic,
                          value: 15, coinReward: 150, progress: 4, completed: false, claimed: false),
        canClaim: false, isClaiming: false, onClaim: {}
    )
    .padding()
    .environment(\.dynamicTypeSize, .accessibility1)
}
