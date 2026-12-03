import SwiftUI

/// Staggered fan of revealed maneuvers. Each card pops in after the previous
/// one so multi-reward boxes get a beat per reward. Styled for the dark
/// scrim behind `RewardRevealView`.
struct ManeuverRewardFan: View {
    let rewards: [ManeuverDefinition]
    let accent: Color
    var headline: String = "New maneuver unlocked!"
    @State private var shown = 0

    private var resolvedHeadline: String {
        rewards.count > 1 ? "New maneuvers unlocked!" : headline
    }

    var body: some View {
        VStack(spacing: 20) {
            Text(resolvedHeadline)
                .font(.system(.title2, design: .rounded, weight: .heavy))
                .foregroundStyle(.white)
                .shadow(color: accent, radius: 14)
            HStack(alignment: .top, spacing: 16) {
                ForEach(Array(rewards.enumerated()), id: \.offset) { index, reward in
                    rewardCard(reward, featured: rewards.count > 1 && index == rewards.count / 2)
                        .scaleEffect(shown > index ? 1 : 0.3)
                        .rotationEffect(.degrees(shown > index ? 0 : -15))
                        .opacity(shown > index ? 1 : 0)
                }
            }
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

    private func rewardCard(_ reward: ManeuverDefinition, featured: Bool) -> some View {
        VStack(spacing: 10) {
            ManeuverIcon(type: reward.type, rarity: reward.rarity, size: featured ? 96 : 72)
            Text(reward.displayName)
                .font(featured ? .headline : .subheadline.weight(.semibold))
                .foregroundStyle(nameColor(for: reward.rarity))
                .shadow(color: reward.rarity.color.opacity(0.7), radius: 8)
            Text(reward.formattedDescription)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: 110)
        .offset(y: featured ? -10 : 0)
    }

    /// Rarity colors like common's gray wash out on the dark scrim, so dim
    /// rarities fall back to a bright neutral that still reads as "low tier".
    private func nameColor(for rarity: Rarity) -> Color {
        rarity == .common ? Color(white: 0.9) : rarity.color
    }
}
