import Foundation

/// Features gated behind tutorial quests. Quest rewards of type "unlock_<feature>"
/// grant the feature once claimed; the API reports them via `unlockedFeatures`.
nonisolated enum TutorialFeature: String, Codable, Sendable, CaseIterable {
    case dailyRewards = "daily_rewards"
    case maneuvers

    var unlockRewardType: String { "unlock_\(rawValue)" }
}

nonisolated struct TutorialQuest: Codable, Equatable, Sendable, Identifiable {
    nonisolated struct Goal: Codable, Equatable, Sendable {
        let type: String
        let target: Int
    }

    nonisolated struct Reward: Codable, Equatable, Sendable {
        let type: String
        let amount: Int
    }

    let id: Int
    let message: String
    let icon: String
    let goal: Goal
    let reward: Reward
    let progress: Int
    let completed: Bool

    var unlockFeature: TutorialFeature? { TutorialFeature.allCases.first { reward.type == $0.unlockRewardType } }
    var unlocksDailyRewards: Bool { unlockFeature == .dailyRewards }
    var isStipendGoal: Bool { goal.type == "claim_stipend" }
    var isPurchaseGoal: Bool { goal.type == "purchase_box" }
    var rewardTitle: String {
        switch unlockFeature {
        case .dailyRewards: "Unlock Daily Rewards"
        case .maneuvers: "Unlock Maneuvers"
        case nil: "\(reward.amount) coins"
        }
    }
    var actionTitle: String { "Collect reward" }
    var progressTitle: String {
        isStipendGoal ? "Daily stipend collected" : isPurchaseGoal ? "Boxes purchased" : "Tiles visited"
    }
    var progressText: String {
        if isStipendGoal { return completed ? "Stipend collected" : "Collect your daily stipend" }
        return isPurchaseGoal ? "\(displayedProgress) / \(goal.target) boxes"
            : "\(displayedProgress) / \(goal.target) tiles"
    }

    var incompleteHint: String {
        isPurchaseGoal ? "Purchase a reward box from the shop." : "Progress updates after your visits sync."
    }
    var displayedProgress: Int { min(max(0, progress), goal.target) }
    var fraction: Double { Double(displayedProgress) / Double(max(1, goal.target)) }
}

nonisolated struct TutorialQuestResponse: Codable, Equatable, Sendable {
    let activeQuest: TutorialQuest?
    let unlockedFeatures: [String]?
    /// Legacy flag kept for older server versions.
    let dailyRewardsUnlocked: Bool?

    var features: Set<TutorialFeature> {
        guard let unlockedFeatures else { return dailyRewardsUnlocked == true ? [.dailyRewards] : [] }
        return Set(unlockedFeatures.compactMap(TutorialFeature.init(rawValue:)))
    }
}

nonisolated struct TutorialQuestClaimResponse: Codable, Sendable {
    let credited: Int
    let coins: Int
    let totalEarnings: Int
    let activeQuest: TutorialQuest?
    let unlockedFeatures: [String]?
    /// Legacy flag kept for older server versions.
    let dailyRewardsUnlocked: Bool?

    var features: Set<TutorialFeature> {
        guard let unlockedFeatures else { return dailyRewardsUnlocked == true ? [.dailyRewards] : [] }
        return Set(unlockedFeatures.compactMap(TutorialFeature.init(rawValue:)))
    }
}
