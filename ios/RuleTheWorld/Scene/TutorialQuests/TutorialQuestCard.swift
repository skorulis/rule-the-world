import SwiftUI

struct TutorialQuestCard: View {
    let quest: TutorialQuest?
    let isLoading: Bool
    let isClaiming: Bool
    let errorMessage: String?
    var onClaim: () -> Void
    var onRetry: () -> Void
    var onOpenDailyRewards: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let quest {
                Label("Your next goal", systemImage: quest.icon)
                    .font(.headline)
                Text(quest.message).font(.subheadline)
                ProgressView(value: quest.fraction)
                    .tint(BannerColor.gold.color)
                    .accessibilityLabel(quest.progressTitle)
                    .accessibilityValue("\(quest.displayedProgress) of \(quest.goal.target)")
                HStack {
                    Text(quest.progressText)
                    Spacer()
                    Text(quest.rewardTitle).bold()
                }
                .font(.caption)
                if quest.completed {
                    Button(isClaiming ? "Claiming…" : quest.actionTitle, action: onClaim)
                        .buttonStyle(GoldButtonStyle(fillsWidth: true))
                        .disabled(isClaiming || isLoading)
                } else if quest.isStipendGoal {
                    Button("Open Daily Rewards", action: onOpenDailyRewards)
                        .buttonStyle(GoldButtonStyle(fillsWidth: true))
                } else {
                    Text(quest.incompleteHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if isLoading {
                ProgressView("Loading your next goal…")
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.secondary)
                Button("Retry sync", action: onRetry)
                    .disabled(isLoading || isClaiming)
            }
        }
        .padding(12)
        .frame(maxWidth: 420, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
    }
}

#Preview("Exploring") {
    TutorialQuestCard(quest: .preview(progress: 2), isLoading: false, isClaiming: false,
                      errorMessage: nil, onClaim: {}, onRetry: {})
        .padding()
}

#Preview("Ready — accessibility") {
    TutorialQuestCard(quest: .preview(progress: 5), isLoading: false, isClaiming: false,
                      errorMessage: nil, onClaim: {}, onRetry: {})
        .padding()
        .environment(\.dynamicTypeSize, .accessibility1)
}

#Preview("Daily stipend") {
    TutorialQuestCard(
        quest: TutorialQuest(id: 2, message: "Open Daily Rewards and collect your daily stipend.", icon: "gift.fill",
                             goal: .init(type: "claim_stipend", target: 1), reward: .init(type: "coins", amount: 50),
                             progress: 0, completed: false),
        isLoading: false, isClaiming: false, errorMessage: nil, onClaim: {}, onRetry: {}
    ).padding()
}

#Preview("Reward box") {
    TutorialQuestCard(
        quest: TutorialQuest(id: 3, message: "Visit the shop and purchase a reward box.", icon: "shippingbox.fill",
                             goal: .init(type: "purchase_box", target: 1),
                             reward: .init(type: "unlock_maneuvers", amount: 0),
                             progress: 0, completed: false),
        isLoading: false, isClaiming: false, errorMessage: nil, onClaim: {}, onRetry: {}
    ).padding()
}

#Preview("Loading") {
    TutorialQuestCard(quest: nil, isLoading: true, isClaiming: false,
                      errorMessage: nil, onClaim: {}, onRetry: {}).padding()
}

#Preview("Retry") {
    TutorialQuestCard(quest: .preview(progress: 2), isLoading: false, isClaiming: false,
                      errorMessage: "Couldn't refresh your tutorial. Connect and retry.",
                      onClaim: {}, onRetry: {}).padding()
}

private extension TutorialQuest {
    static func preview(progress: Int) -> TutorialQuest {
        TutorialQuest(id: 1, message: "Explore your surroundings to visit 5 different tiles. "
                      + "Visiting tiles adds your troops and helps you claim territory.",
                      icon: "map.fill", goal: .init(type: "visit_tiles", target: 5),
                      reward: .init(type: "unlock_daily_rewards", amount: 0),
                      progress: progress, completed: progress >= 5)
    }
}
