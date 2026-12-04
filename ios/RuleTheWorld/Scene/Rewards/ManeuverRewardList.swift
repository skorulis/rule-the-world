import SwiftUI

/// Vertical list of revealed maneuvers. Each row pops in after the previous
/// one so multi-reward boxes get a beat per reward. Styled for the dark
/// scrim behind `RewardRevealView`.
struct ManeuverRewardList: View {
    let rewards: [ManeuverDefinition]
    let accent: Color
    var headline: String = "New maneuver unlocked!"
    @State private var shown = 0

    private var resolvedHeadline: String {
        rewards.count > 1 ? "New maneuvers unlocked!" : headline
    }

    var body: some View {
        VStack(spacing: 24) {
            Text(resolvedHeadline)
                .font(.system(.title2, design: .rounded, weight: .heavy))
                .foregroundStyle(.white)
                .shadow(color: accent, radius: 14)
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(rewards.enumerated()), id: \.offset) { index, reward in
                    rewardRow(reward)
                        .scaleEffect(shown > index ? 1 : 0.6)
                        .offset(y: shown > index ? 0 : 16)
                        .opacity(shown > index ? 1 : 0)
                }
            }
            .frame(maxWidth: 320, alignment: .leading)
        }
        .multilineTextAlignment(.center)
        .onAppear {
            for index in rewards.indices {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6).delay(Double(index) * 0.15)) {
                    shown = index + 1
                }
            }
        }
    }

    private func rewardRow(_ reward: ManeuverDefinition) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ManeuverIcon(type: reward.type, rarity: reward.rarity, size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text(reward.displayName)
                    .font(.headline)
                    .foregroundStyle(nameColor(for: reward.rarity))
                    .shadow(color: reward.rarity.color.opacity(0.7), radius: 8)
                    .multilineTextAlignment(.leading)
                Text(reward.formattedDescription)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// Rarity colors like common's gray wash out on the dark scrim, so dim
    /// rarities fall back to a bright neutral that still reads as "low tier".
    private func nameColor(for rarity: Rarity) -> Color {
        rarity == .common ? Color(white: 0.9) : rarity.color
    }
}
