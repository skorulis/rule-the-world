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

    var displayedProgress: Int { min(max(0, progress), goal.target) }
    var fraction: Double { Double(displayedProgress) / Double(max(1, goal.target)) }
}

nonisolated struct TutorialQuestResponse: Codable, Equatable, Sendable {
    let activeQuest: TutorialQuest?
}

nonisolated struct TutorialQuestClaimResponse: Codable, Sendable {
    let credited: Int
    let coins: Int
    let totalEarnings: Int
    let activeQuest: TutorialQuest?
}
