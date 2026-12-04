#if DEBUG
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct TutorialQuestResetTests {
    @Test func resetRequestUsesPostAndRejectsProductionResponse() throws {
        let request = ResetTutorialQuestsRequest()
        #expect(request.method == "POST")
        #expect(request.endpoint == "api/debug/tutorial-quests/reset")
        #expect(request.body == nil)
        let response = HTTPURLResponse(url: URL(string: "http://test/api/debug/tutorial-quests/reset")!,
                                       statusCode: 404, httpVersion: nil, headerFields: nil)!
        #expect(throws: QuestRequestFailure.self) {
            try request.decode(data: Data(#"{"error":"Not found"}"#.utf8), response: response)
        }
    }

    @Test func resetReloadsSharedStateWithoutRestartingOrChangingCoins() async throws {
        var reset = false
        let context = try DailyQuestTestContext { request in
            if request.url?.path == "/api/debug/tutorial-quests/reset" {
                reset = true
                return (#"{"reset":true}"#, 200)
            }
            return (reset ? TutorialQuestTests.body() : #"{"activeQuest":null}"#, 200)
        }
        await context.tutorial.refresh()
        #expect(context.tutorial.activeQuest == nil)
        #expect(try await context.tutorial.resetTutorialQuests())
        #expect(context.tutorial.activeQuest?.id == 1)
        #expect(context.tutorial.activeQuest?.progress == 5)
        #expect(context.profile.summary?.coins == 10)
        #expect(!context.tutorial.isClaiming)
    }

    @Test func staleRefreshCannotUndoResetAndConcurrentResetIsIgnored() async throws {
        let gate = AccountRequestGate()
        let resetGate = AccountRequestGate()
        var reset = false
        var resets = 0
        let context = try DailyQuestTestContext { request in
            if request.url?.path == "/api/debug/tutorial-quests/reset" {
                resets += 1
                await resetGate.suspend()
                reset = true
                return (#"{"reset":true}"#, 200)
            }
            if !reset {
                await gate.suspend()
                return (#"{"activeQuest":null}"#, 200)
            }
            return (TutorialQuestTests.body(), 200)
        }
        let load = Task { await context.tutorial.refresh() }
        await gate.waitUntilStarted()
        let resetting = Task { try await context.tutorial.resetTutorialQuests() }
        await resetGate.waitUntilStarted()
        #expect(try await context.tutorial.resetTutorialQuests() == false)
        #expect(resets == 1)
        await resetGate.release()
        #expect(try await resetting.value)
        await gate.release()
        await load.value
        #expect(context.tutorial.activeQuest?.id == 1)
    }

    @Test func failedResetPreservesCurrentQuest() async throws {
        let context = try DailyQuestTestContext { request in
            if request.url?.path == "/api/debug/tutorial-quests/reset" {
                return (#"{"error":"Not found"}"#, 404)
            }
            return (TutorialQuestTests.body(), 200)
        }
        await context.tutorial.refresh()
        await #expect(throws: QuestRequestFailure.self) {
            try await context.tutorial.resetTutorialQuests()
        }
        #expect(context.tutorial.activeQuest?.id == 1)
        #expect(!context.tutorial.isClaiming)
    }

    @Test func accountSwitchRejectsLateResetResponse() async throws {
        let gate = AccountRequestGate()
        let context = try DailyQuestTestContext { _ in
            await gate.suspend()
            return (#"{"reset":true}"#, 200)
        }
        let task = Task { try await context.tutorial.resetTutorialQuests() }
        await gate.waitUntilStarted()
        context.database.session.invalidate()
        context.tutorial.reset()
        context.database.session.activate()
        await gate.release()
        #expect(try await task.value == false)
        #expect(context.tutorial.activeQuest == nil)
        #expect(!context.tutorial.hasLoaded)
    }
}
#endif
