import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct DailyQuestsViewModelTests {
    private struct Context {
        let session: AccountSession
        let profile: ProfileSummaryStore
        let visits: HexVisitLogStore
    }

    private func makeModel(
        handler: @escaping (URLRequest) async throws -> (String, Int)
    ) throws -> (DailyQuestsViewModel, Context) {
        let database = try AppDatabase.inMemory()
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("token")
        let service = AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            let (body, status) = try await handler(request)
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status,
                                                    httpVersion: nil, headerFields: nil)!)
        })
        let profile = ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore())
        profile.save(try JSONDecoder().decode(ProfileSummary.self, from: Data(#"{"coins":10}"#.utf8)))
        let visits = HexVisitLogStore(database: database)
        let sync = HexVisitSyncService(
            store: visits, hexInfoStore: HexInfoStore(database: database),
            uploader: service, tokenStore: tokens
        )
        let profileService = ProfileService(service: service, store: profile, session: database.session)
        let model = DailyQuestsViewModel(
            questsService: DailyQuestService(
                service: service,
                profileService: profileService,
                session: database.session, seenStore: DailyQuestSeenStore(database: database)
            ),
            session: database.session, syncService: sync, service: service, profileService: profileService,
            tutorialQuests: TutorialQuestService(service: service, profileService: profileService,
                                                session: database.session)
        )
        model.now = { Date(timeIntervalSince1970: 1_796_040_000) }
        return (model, Context(session: database.session, profile: profile, visits: visits))
    }

    private func claimBody(credited: Int = 25) -> String {
        """
        {"credited":\(credited),"coins":35,"totalEarnings":45,
        "today":\(DailyQuestTests.todayBody(claimed: true))}
        """
    }

    private var rewardsBody: String {
        """
        {"coins":42,"dailyRewardAvailableAt":"2026-11-24T00:00:00.000Z",
        "stipendAvailableAt":"2026-11-24T00:00:00.000Z","stipend":12}
        """
    }

}

extension DailyQuestsViewModelTests {
    @Test func loadsDailyBoxAndStipendFromProfile() async throws {
        let body = rewardsBody
        let (model, _) = try makeModel { request in
            #expect(request.url?.path == "/api/me")
            return (body, 200)
        }
        await model.loadRewards()
        #expect(model.dailyReward.availableAt == Date(timeIntervalSince1970: 1_795_478_400))
        #expect(model.stipend.availableAt == model.dailyReward.availableAt)
        #expect(model.stipend.amount == 12)
        #expect(model.rewardsErrorMessage == nil)
    }

    @Test func cachedRewardsRemainAvailableOffline() async throws {
        let (model, context) = try makeModel { _ in throw URLError(.notConnectedToInternet) }
        context.profile.save(try JSONDecoder().decode(ProfileSummary.self, from: Data(rewardsBody.utf8)))
        await model.loadRewards()
        #expect(model.dailyReward.availableAt != nil)
        #expect(model.stipend.amount == 12)
        #expect(model.rewardsErrorMessage != nil)
    }

    @Test func failedProfileDoesNotHideQuestsAndCanRetry() async throws {
        var fails = true
        let body = rewardsBody
        let (model, _) = try makeModel { request in
            if request.url?.path == "/api/me" {
                if fails { throw URLError(.notConnectedToInternet) }
                return (body, 200)
            }
            return (DailyQuestTests.todayBody(), 200)
        }
        await model.loadRewards()
        await model.load(synchronize: false)
        #expect(model.rewardsErrorMessage != nil)
        #expect(model.quests.count == 1)
        #expect(model.errorMessage == nil)
        fails = false
        await model.loadRewards()
        #expect(model.rewardsErrorMessage == nil)
    }

    @Test func failedQuestsDoNotHideRewards() async throws {
        let body = rewardsBody
        let (model, _) = try makeModel { request in
            guard request.url?.path == "/api/me" else { throw URLError(.notConnectedToInternet) }
            return (body, 200)
        }
        await model.load(synchronize: false)
        await model.loadRewards()
        #expect(model.errorMessage != nil)
        #expect(model.rewardsErrorMessage == nil)
        #expect(model.stipend.amount == 12)
    }

    @Test func oldAccountProfileCannotPublishRewards() async throws {
        let gate = AccountRequestGate()
        let body = rewardsBody
        let (model, context) = try makeModel { _ in
            await gate.suspend()
            return (body, 200)
        }
        let task = Task { await model.loadRewards() }
        await gate.waitUntilStarted()
        context.session.invalidate()
        context.session.activate()
        await gate.release()
        await task.value
        #expect(model.dailyReward.availableAt == nil)
        #expect(model.stipend.amount == nil)
    }

    @Test func newestRewardsRefreshWins() async throws {
        let gate = AccountRequestGate()
        var calls = 0
        let body = rewardsBody
        let (model, _) = try makeModel { _ in
            calls += 1
            if calls == 1 {
                await gate.suspend()
                return (#"{"stipend":1}"#, 200)
            }
            return (body, 200)
        }
        let first = Task { await model.loadRewards() }
        await gate.waitUntilStarted()
        await model.loadRewards()
        await gate.release()
        await first.value
        #expect(model.stipend.amount == 12)
    }

    @Test func claimRefreshDoesNotReapplyStaleCachedAvailabilityOnFailure() async throws {
        var fails = false
        let body = rewardsBody
        let (model, _) = try makeModel { _ in
            if fails { throw URLError(.notConnectedToInternet) }
            return (body, 200)
        }
        await model.loadRewards()
        let nextReset = Date(timeIntervalSince1970: 1_795_564_800)
        model.dailyReward.update(availableAt: nextReset)
        fails = true
        await model.rewardClaimed()
        #expect(model.dailyReward.availableAt == nextReset)
        #expect(model.rewardsErrorMessage != nil)
    }

    @Test func stipendCollectionUpdatesWalletEvenWhenRefreshFails() async throws {
        let (model, context) = try makeModel { _ in throw URLError(.notConnectedToInternet) }
        await model.stipendCollected(StipendResponse(stipend: 12, coins: 22))
        #expect(context.profile.summary?.coins == 22)
        #expect(model.rewardsErrorMessage != nil)
    }

    @Test func successfulClaimRefreshLoadsAuthoritativeAvailability() async throws {
        var calls = 0
        let body = rewardsBody
        let (model, _) = try makeModel { _ in
            calls += 1
            return (calls == 1 ? body : #"{"stipend":20,"dailyRewardAvailableAt":"2026-11-25T00:00:00.000Z"}"#, 200)
        }
        await model.loadRewards()
        await model.rewardClaimed()
        #expect(calls == 2)
        #expect(model.dailyReward.availableAt == Date(timeIntervalSince1970: 1_795_564_800))
        #expect(model.stipend.amount == 20)
    }

    @Test func profileRefreshStartedBeforeClaimCannotRestoreOldAvailability() async throws {
        let gate = AccountRequestGate()
        let body = rewardsBody
        let (model, _) = try makeModel { _ in
            await gate.suspend()
            return (body, 200)
        }
        let refresh = Task { await model.loadRewards() }
        await gate.waitUntilStarted()
        let nextReset = Date(timeIntervalSince1970: 1_795_564_800)
        model.dailyReward.update(availableAt: nextReset)
        await gate.release()
        await refresh.value
        #expect(model.dailyReward.availableAt == nextReset)
    }

    @Test func loadsServerConfirmedProgressAfterEmptySync() async throws {
        var calls = 0
        let (model, _) = try makeModel { _ in
            calls += 1
            return (DailyQuestTests.todayBody(progress: 2), 200)
        }
        await model.load()
        #expect(calls == 1)
        #expect(model.quests.first?.displayedProgress == 2)
        #expect(model.errorMessage == nil)
        #expect(!model.isLoading)
    }

    @Test func failedVisitSyncStillDisplaysServerConfirmedProgress() async throws {
        var paths: [String] = []
        let (model, context) = try makeModel { request in
            paths.append(request.url!.path)
            if request.url?.path == "/api/hex-visits/batch" { throw URLError(.notConnectedToInternet) }
            return (DailyQuestTests.todayBody(progress: 2), 200)
        }
        _ = try await context.visits.record(HexVisitLog(
            timestamp: .now, cell: HexCell(rawValue: 0x8A283082876FFFF),
            latitude: -33.89, longitude: 151.19, speed: 2, score: 1
        ))
        await model.load()
        #expect(paths == ["/api/hex-visits/batch", "/api/today"])
        #expect(model.quests.first?.displayedProgress == 2)
        #expect(model.errorMessage == nil)
    }

    @Test func loadFailureCanBeRetried() async throws {
        var fails = true
        let (model, _) = try makeModel { _ in
            if fails { throw URLError(.notConnectedToInternet) }
            return (DailyQuestTests.todayBody(), 200)
        }
        await model.load(synchronize: false)
        #expect(model.errorMessage != nil)
        fails = false
        await model.load(synchronize: false)
        #expect(model.errorMessage == nil)
        #expect(model.quests.count == 1)
    }

    @Test func successfulClaimUpdatesWalletAndShowsCoinReward() async throws {
        let body = claimBody()
        let (model, context) = try makeModel { request in
            (request.url?.path == "/api/quests/claim" ? body : DailyQuestTests.todayBody(), 200)
        }
        await model.load(synchronize: false)
        await model.claim(try #require(model.quests.first))
        #expect(model.quests.first?.claimed == true)
        #expect(model.rewardCoins == 25)
        #expect(model.revealPhase == .revealed)
        #expect(context.profile.summary?.coins == 35)
        model.dismissReward()
        #expect(model.revealPhase == nil)
    }

    @Test func alreadyPaidRetryDoesNotRevealAnotherReward() async throws {
        let body = claimBody(credited: 0)
        let (model, _) = try makeModel { request in
            (request.url?.path == "/api/quests/claim" ? body : DailyQuestTests.todayBody(), 200)
        }
        await model.load(synchronize: false)
        await model.claim(try #require(model.quests.first))
        #expect(model.quests.first?.claimed == true)
        #expect(model.rewardCoins == 0)
        #expect(model.revealPhase == nil)
    }

    @Test func failedClaimRefreshesStateWithoutChangingWallet() async throws {
        let (model, context) = try makeModel { request in
            request.url?.path == "/api/quests/claim"
                ? (#"{"error":"This quest has expired"}"#, 409) : (DailyQuestTests.todayBody(), 200)
        }
        await model.load(synchronize: false)
        await model.claim(try #require(model.quests.first))
        #expect(model.revealPhase == nil)
        #expect(model.errorMessage != nil)
        #expect(context.profile.summary?.coins == 10)
    }

    @Test func oldAccountResponseCannotPublishAfterLogoutAndLogin() async throws {
        let gate = AccountRequestGate()
        let (model, context) = try makeModel { _ in
            await gate.suspend()
            return (DailyQuestTests.todayBody(), 200)
        }
        let task = Task { await model.load(synchronize: false) }
        await gate.waitUntilStarted()
        context.session.invalidate()
        context.session.activate()
        await gate.release()
        await task.value
        #expect(model.today == nil)
        #expect(model.revealPhase == nil)
    }

    @Test func oldAccountClaimCannotPublishCoinsOrReward() async throws {
        let gate = AccountRequestGate()
        let body = claimBody()
        let (model, context) = try makeModel { request in
            if request.url?.path == "/api/quests/claim" {
                await gate.suspend()
                return (body, 200)
            }
            return (DailyQuestTests.todayBody(), 200)
        }
        await model.load(synchronize: false)
        let quest = try #require(model.quests.first)
        let task = Task { await model.claim(quest) }
        await gate.waitUntilStarted()
        context.session.invalidate()
        context.session.activate()
        await gate.release()
        await task.value
        await model.tick()
        #expect(context.profile.summary?.coins == 10)
        #expect(model.revealPhase == nil)
        #expect(model.today == nil)
    }

    @Test func newestRefreshWinsOverAnOlderResponse() async throws {
        let gate = AccountRequestGate()
        var calls = 0
        let (model, _) = try makeModel { _ in
            calls += 1
            if calls == 1 {
                await gate.suspend()
                return (DailyQuestTests.todayBody(progress: 1), 200)
            }
            return (DailyQuestTests.todayBody(progress: 4), 200)
        }
        let first = Task { await model.load(synchronize: false) }
        await gate.waitUntilStarted()
        await model.load(synchronize: false)
        await gate.release()
        await first.value
        #expect(model.quests.first?.progress == 4)
    }

    @Test func incompleteQuestCannotBeClaimed() async throws {
        var claims = 0
        let (model, _) = try makeModel { request in
            if request.url?.path == "/api/quests/claim" { claims += 1 }
            return (DailyQuestTests.todayBody(progress: 2), 200)
        }
        await model.load(synchronize: false)
        await model.claim(try #require(model.quests.first))
        #expect(claims == 0)
        #expect(model.revealPhase == nil)
    }

    @Test func duplicateClaimTapsSendOneRequest() async throws {
        let gate = AccountRequestGate()
        let body = claimBody()
        var claims = 0
        let (model, _) = try makeModel { request in
            if request.url?.path == "/api/quests/claim" {
                claims += 1
                await gate.suspend()
                return (body, 200)
            }
            return (DailyQuestTests.todayBody(), 200)
        }
        await model.load(synchronize: false)
        let quest = try #require(model.quests.first)
        let first = Task { await model.claim(quest) }
        await gate.waitUntilStarted()
        await model.claim(quest)
        #expect(claims == 1)
        await gate.release()
        await first.value
        #expect(model.quests.first?.claimed == true)
    }

    @Test func syncCompletionRefreshDuringClaimIsDeferredNotLost() async throws {
        let gate = AccountRequestGate()
        let body = claimBody()
        var reads = 0
        let (model, _) = try makeModel { request in
            if request.url?.path == "/api/quests/claim" {
                await gate.suspend()
                return (body, 200)
            }
            reads += 1
            return (DailyQuestTests.todayBody(claimed: reads > 1), 200)
        }
        await model.load(synchronize: false)
        let quest = try #require(model.quests.first)
        let claim = Task { await model.claim(quest) }
        await gate.waitUntilStarted()
        await model.load(synchronize: false)
        #expect(reads == 1)
        await gate.release()
        await claim.value
        await model.tick()
        #expect(reads == 2)
        #expect(model.quests.first?.claimed == true)
    }

    @Test func resetRefreshesAndDisablesExpiredClaims() async throws {
        var calls = 0
        let (model, _) = try makeModel { _ in
            calls += 1
            return (DailyQuestTests.todayBody(), 200)
        }
        await model.load(synchronize: false)
        let initial = model.now()
        model.now = { initial.addingTimeInterval(43_201) }
        #expect(model.hasExpired)
        await model.tick()
        #expect(calls == 2)
    }
}
