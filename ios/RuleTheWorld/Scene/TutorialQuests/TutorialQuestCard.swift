import SwiftUI

struct TutorialQuestCard: View {
    let quest: TutorialQuest?
    let isLoading: Bool
    let isClaiming: Bool
    let errorMessage: String?
    var onClaim: () -> Void
    var onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let quest {
                Label("Your next goal", systemImage: quest.icon)
                    .font(.headline)
                Text(quest.message).font(.subheadline)
                ProgressView(value: quest.fraction)
                    .tint(BannerColor.gold.color)
                    .accessibilityLabel("Tiles visited")
                    .accessibilityValue("\(quest.displayedProgress) of \(quest.goal.target)")
                HStack {
                    Text("\(quest.displayedProgress) / \(quest.goal.target) tiles")
                    Spacer()
                    Text("\(quest.reward.amount) coins").bold()
                }
                .font(.caption)
                if quest.completed {
                    Button(isClaiming ? "Claiming…" : "Claim reward", action: onClaim)
                        .buttonStyle(GoldButtonStyle(fillsWidth: true))
                        .disabled(isClaiming || isLoading)
                } else {
                    Text("Progress updates after your visits sync.")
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
        TutorialQuest(id: 1, message: "Walk around to visit 5 different tiles. "
                      + "Visiting tiles adds your troops and helps you claim territory.",
                      icon: "figure.walk", goal: .init(type: "visit_tiles", target: 5),
                      reward: .init(type: "coins", amount: 15), progress: progress, completed: progress >= 5)
    }
}
