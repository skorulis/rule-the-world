import Foundation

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

    var unlocksDailyRewards: Bool { reward.type == "unlock_daily_rewards" }
    var isStipendGoal: Bool { goal.type == "claim_stipend" }
    var rewardTitle: String { unlocksDailyRewards ? "Unlock Daily Rewards" : "\(reward.amount) coins" }
    var actionTitle: String { unlocksDailyRewards ? "Unlock Daily Rewards" : "Claim reward" }
    var progressTitle: String { isStipendGoal ? "Daily stipend collected" : "Tiles visited" }
    var progressText: String {
        isStipendGoal ? (completed ? "Stipend collected" : "Collect your daily stipend")
            : "\(displayedProgress) / \(goal.target) tiles"
    }

    var displayedProgress: Int { min(max(0, progress), goal.target) }
    var fraction: Double { Double(displayedProgress) / Double(max(1, goal.target)) }
}

nonisolated struct TutorialQuestResponse: Codable, Equatable, Sendable {
    let activeQuest: TutorialQuest?
    let dailyRewardsUnlocked: Bool?
}

nonisolated struct TutorialQuestClaimResponse: Codable, Sendable {
    let credited: Int
    let coins: Int
    let totalEarnings: Int
    let activeQuest: TutorialQuest?
    let dailyRewardsUnlocked: Bool?
}
