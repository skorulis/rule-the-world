import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct TutorialQuestTests {
    static func body(progress: Int = 5) -> String {
        """
        {"activeQuest":{"id":1,"message":"Visit five different tiles","icon":"figure.walk",
        "goal":{"type":"visit_tiles","target":5},"reward":{"type":"coins","amount":15},
        "progress":\(progress),"completed":\(progress >= 5)}}
        """
    }

    @Test func decodesProgressAndExhaustedSequence() throws {
        let response = try JSONDecoder().decode(TutorialQuestResponse.self, from: Data(Self.body(progress: 9).utf8))
        #expect(response.activeQuest?.displayedProgress == 5)
        #expect(response.activeQuest?.fraction == 1)
        let empty = try JSONDecoder().decode(TutorialQuestResponse.self, from: Data(#"{"activeQuest":null}"#.utf8))
        #expect(empty.activeQuest == nil)
    }

    @Test func decodesPurchaseBoxGoalProgress() throws {
        let response = try JSONDecoder().decode(TutorialQuestResponse.self, from: Data("""
            {"unlockedFeatures":["daily_rewards"],
            "activeQuest":{"id":3,"message":"Buy a reward box","icon":"shippingbox.fill",
            "goal":{"type":"purchase_box","target":1},"reward":{"type":"unlock_maneuvers","amount":0},
            "progress":0,"completed":false}}
            """.utf8))
        let quest = response.activeQuest
        #expect(response.features == [.dailyRewards])
        #expect(quest?.isPurchaseGoal == true)
        #expect(quest?.isStipendGoal == false)
        #expect(quest?.unlockFeature == .maneuvers)
        #expect(quest?.rewardTitle == "Unlock Maneuvers")
        #expect(quest?.progressTitle == "Boxes purchased")
        #expect(quest?.progressText == "0 / 1 boxes")
        #expect(quest?.incompleteHint == "Purchase a reward box from the shop.")
    }

    @Test func requestsEncodeOnlyQuestIDAndDecodeErrors() throws {
        let request = ClaimTutorialQuestRequest(questId: 1)
        let payload = try #require(JSONSerialization.jsonObject(with: try #require(request.body)) as? [String: Int])
        #expect(payload == ["questId": 1])
        #expect(request.method == "POST")
        #expect(TutorialQuestRequest().endpoint == "api/tutorial-quests")
        let response = try #require(HTTPURLResponse(url: URL(string: "http://test/api/tutorial-quests/claim")!,
                                                   statusCode: 409, httpVersion: nil, headerFields: nil))
        #expect(throws: QuestRequestFailure.self) {
            try request.decode(data: Data(#"{"error":"Quest is not complete"}"#.utf8), response: response)
        }
    }

    @Test func loadAndClaimUpdateBalanceAndRemoveFinalCard() async throws {
        let context = try DailyQuestTestContext { request in
            if request.httpMethod == "POST" {
                return (#"{"credited":15,"coins":25,"totalEarnings":35,"activeQuest":null}"#, 200)
            }
            return (Self.body(), 200)
        }
        await context.tutorial.refresh()
        #expect(context.tutorial.activeQuest?.id == 1)
        await context.tutorial.claim()
        #expect(context.profile.summary?.coins == 25)
        #expect(context.tutorial.activeQuest == nil)
        #expect(context.tutorial.hasLoaded)
        #expect(!context.tutorial.isClaiming)
    }

    @Test func incompleteQuestCannotClaimAndOfflineRefreshKeepsProgress() async throws {
        var fail = false
        var posts = 0
        let context = try DailyQuestTestContext { request in
            if request.httpMethod == "POST" { posts += 1 }
            if fail { throw URLError(.notConnectedToInternet) }
            return (Self.body(progress: 2), 200)
        }
        await context.tutorial.refresh()
        await context.tutorial.claim()
        #expect(posts == 0)
        fail = true
        await context.tutorial.refresh()
        #expect(context.tutorial.activeQuest?.progress == 2)
        #expect(context.tutorial.errorMessage != nil)
        #expect(!context.tutorial.isLoading)
    }

    @Test func refreshTriggersCoalesce() async throws {
        let gate = AccountRequestGate()
        var reads = 0
        let context = try DailyQuestTestContext { _ in
            reads += 1
            if reads == 1 { await gate.suspend() }
            return (Self.body(), 200)
        }
        let task = Task { await context.tutorial.refresh() }
        await gate.waitUntilStarted()
        await context.tutorial.refresh()
        await context.tutorial.refresh()
        await gate.release()
        await task.value
        #expect(reads == 2)
        #expect(!context.tutorial.isLoading)
    }

    @Test func preClaimRefreshCannotRestoreOldQuest() async throws {
        let gate = AccountRequestGate()
        var reads = 0
        let context = try DailyQuestTestContext { request in
            if request.httpMethod == "POST" {
                return (#"{"credited":15,"coins":25,"totalEarnings":35,"activeQuest":null}"#, 200)
            }
            reads += 1
            if reads == 2 { await gate.suspend() }
            return (Self.body(), 200)
        }
        await context.tutorial.refresh()
        let task = Task { await context.tutorial.refresh() }
        await gate.waitUntilStarted()
        await context.tutorial.claim()
        await gate.release()
        await task.value
        #expect(context.tutorial.activeQuest == nil)
        #expect(context.profile.summary?.coins == 25)
    }

    @Test func ambiguousClaimReconcilesStateAndBalance() async throws {
        var posted = false
        let context = try DailyQuestTestContext { request in
            if request.httpMethod == "POST" {
                posted = true
                throw URLError(.networkConnectionLost)
            }
            if request.url?.path == "/api/me" { return (#"{"coins":25}"#, 200) }
            return (posted ? #"{"activeQuest":null}"# : Self.body(), 200)
        }
        await context.tutorial.refresh()
        await context.tutorial.claim()
        #expect(context.tutorial.activeQuest == nil)
        #expect(context.profile.summary?.coins == 25)
        #expect(!context.tutorial.isClaiming)
    }

    @Test func accountSwitchRejectsLateClaimAndBalance() async throws {
        let gate = AccountRequestGate()
        let context = try DailyQuestTestContext { request in
            if request.httpMethod == "POST" {
                await gate.suspend()
                return (#"{"credited":15,"coins":25,"totalEarnings":35,"activeQuest":null}"#, 200)
            }
            return (Self.body(), 200)
        }
        await context.tutorial.refresh()
        let task = Task { await context.tutorial.claim() }
        await gate.waitUntilStarted()
        context.database.session.invalidate()
        context.tutorial.reset()
        context.database.session.activate()
        await gate.release()
        await task.value
        #expect(context.tutorial.activeQuest == nil)
        #expect(!context.tutorial.hasLoaded)
        #expect(context.profile.summary?.coins == 10)
    }

    @Test func concurrentClaimsSerializeAndRefreshWaitsForClaim() async throws {
        let gate = AccountRequestGate()
        var posts = 0
        var claimed = false
        let context = try DailyQuestTestContext { request in
            if request.httpMethod == "POST" {
                posts += 1
                await gate.suspend()
                claimed = true
                return (#"{"credited":15,"coins":25,"totalEarnings":35,"activeQuest":null}"#, 200)
            }
            return (claimed ? #"{"activeQuest":null}"# : Self.body(), 200)
        }
        await context.tutorial.refresh()
        let task = Task { await context.tutorial.claim() }
        await gate.waitUntilStarted()
        await context.tutorial.claim()
        await context.tutorial.refresh()
        #expect(posts == 1)
        await gate.release()
        await task.value
        #expect(context.tutorial.activeQuest == nil)
        #expect(!context.tutorial.isLoading)
        #expect(!context.tutorial.isClaiming)
    }

    @Test func logoutRejectsLateLoad() async throws {
        let gate = AccountRequestGate()
        let context = try DailyQuestTestContext { _ in
            await gate.suspend()
            return (Self.body(), 200)
        }
        let task = Task { await context.tutorial.refresh() }
        await gate.waitUntilStarted()
        context.database.session.invalidate()
        context.tutorial.reset()
        context.database.session.activate()
        await gate.release()
        await task.value
        #expect(context.tutorial.activeQuest == nil)
        #expect(!context.tutorial.hasLoaded)
    }

    @Test func cancelledLoadClearsBusyStateWithoutPublishing() async throws {
        let gate = AccountRequestGate()
        let context = try DailyQuestTestContext { _ in
            await gate.suspend()
            return (Self.body(), 200)
        }
        let task = Task { await context.tutorial.refresh() }
        await gate.waitUntilStarted()
        task.cancel()
        await gate.release()
        await task.value
        #expect(!context.tutorial.isLoading)
        #expect(!context.tutorial.hasLoaded)
    }
}
