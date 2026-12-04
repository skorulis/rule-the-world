import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct TutorialUnlockTests {
    private static let unlock = """
        {"dailyRewardsUnlocked":false,"activeQuest":{"id":1,"message":"Visit five different tiles","icon":"map.fill",
        "goal":{"type":"visit_tiles","target":5},"reward":{"type":"unlock_daily_rewards","amount":0},
        "progress":5,"completed":true}}
        """

    private static func stipend(completed: Bool = false) -> String {
        """
        {"dailyRewardsUnlocked":true,"activeQuest":{"id":2,"message":"Collect your stipend","icon":"gift.fill",
        "goal":{"type":"claim_stipend","target":1},"reward":{"type":"coins","amount":30},
        "progress":\(completed ? 1 : 0),"completed":\(completed)}}
        """
    }

    @Test func unlockChangesAccessWithoutAwardingCoinsAndAdvancesToStipend() async throws {
        let context = try DailyQuestTestContext { request in
            if request.httpMethod == "POST" {
                return (Self.stipend().replacingOccurrences(of: "{\"dailyRewardsUnlocked\"",
                    with: "{\"credited\":0,\"coins\":10,\"totalEarnings\":20,\"dailyRewardsUnlocked\""), 200)
            }
            return (Self.unlock, 200)
        }
        #expect(!context.tutorial.dailyRewardsUnlocked)
        await context.tutorial.refresh()
        #expect(!context.tutorial.dailyRewardsUnlocked)
        #expect(context.tutorial.activeQuest?.actionTitle == "Unlock Daily Rewards")
        await context.tutorial.claim()
        #expect(context.tutorial.dailyRewardsUnlocked)
        #expect(context.tutorial.activeQuest?.id == 2)
        #expect(context.tutorial.activeQuest?.isStipendGoal == true)
        #expect(context.tutorial.activeQuest?.rewardTitle == "30 coins")
        #expect(context.profile.summary?.coins == 10)
        context.tutorial.reset()
        #expect(!context.tutorial.dailyRewardsUnlocked)
    }

    @Test func stipendCollectionRefreshesTutorialAndBonusCreditsBalance() async throws {
        var collected = false
        let context = try DailyQuestTestContext { request in
            switch request.url?.path {
            case "/api/me": return (#"{"coins":20}"#, 200)
            case "/api/tutorial-quests/claim":
                return ("""
                    {"credited":30,"coins":50,"totalEarnings":50,"activeQuest":null,"dailyRewardsUnlocked":true}
                    """, 200)
            default: return (Self.stipend(completed: collected), 200)
            }
        }
        await context.tutorial.refresh()
        #expect(context.tutorial.activeQuest?.completed == false)
        let model = DailyQuestsViewModel(questsService: context.quests, session: context.database.session,
                                        syncService: context.sync, service: context.service,
                                        profileService: context.profileService, tutorialQuests: context.tutorial)
        collected = true
        await model.stipendCollected(StipendResponse(stipend: 10, coins: 20))
        #expect(context.tutorial.activeQuest?.completed == true)
        await context.tutorial.claim()
        #expect(context.profile.summary?.coins == 50)
        #expect(context.tutorial.activeQuest == nil)
        #expect(context.tutorial.dailyRewardsUnlocked)
    }

    @Test func missingUnlockFlagFailsClosedAndPreviouslyUnlockedPlayersKeepAccess() async throws {
        var body = #"{"activeQuest":null}"#
        let context = try DailyQuestTestContext { _ in (body, 200) }
        await context.tutorial.refresh()
        #expect(!context.tutorial.dailyRewardsUnlocked)
        body = Self.stipend(completed: true)
        await context.tutorial.refresh()
        #expect(context.tutorial.dailyRewardsUnlocked)
        #expect(context.tutorial.activeQuest?.completed == true)
    }
}
