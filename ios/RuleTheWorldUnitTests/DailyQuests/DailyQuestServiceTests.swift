import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct DailyQuestTestContext {
    let database: AppDatabase
    let quests: DailyQuestService
    let tutorial: TutorialQuestService
    let sync: HexVisitSyncService
    let profile: ProfileSummaryStore
    let service: AuthenticatedService
    let profileService: ProfileService

    init(database: AppDatabase? = nil,
         handler: @escaping (URLRequest) async throws -> (String, Int) = { _ in
             (DailyQuestTests.todayBody(), 200)
         }) throws {
        let database = try database ?? AppDatabase.inMemory()
        self.database = database
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("token")
        let service = AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            let (body, status) = try await handler(request)
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status,
                                                    httpVersion: nil, headerFields: nil)!)
        })
        let profile = ProfileSummaryStore(keyValueStore: InMemoryKeyValueStore())
        profile.save(try JSONDecoder().decode(ProfileSummary.self, from: Data(#"{"coins":10}"#.utf8)))
        self.profile = profile
        self.service = service
        let profileService = ProfileService(service: service, store: profile, session: database.session)
        self.profileService = profileService
        tutorial = TutorialQuestService(service: service, profileService: profileService, session: database.session)
        quests = DailyQuestService(
            service: service,
            profileService: profileService,
            session: database.session, seenStore: DailyQuestSeenStore(database: database)
        )
        quests.now = { Date(timeIntervalSince1970: 1_796_040_000) }
        sync = HexVisitSyncService(
            store: HexVisitLogStore(database: database), hexInfoStore: HexInfoStore(database: database),
            uploader: service, tokenStore: tokens
        )
    }
}

@MainActor
struct DailyQuestServiceTests {
    private func threeQuests() -> String {
        """
        {"day":"2026-11-30","serverNow":"2026-11-30T12:00:00Z","resetsAt":"2026-12-01T00:00:00Z",
        "quests":[
        {"id":"a","catalogId":1,"type":"visit_tiles","rarity":"common",
        "value":5,"coinReward":25,"progress":5,"completed":true,"claimed":false},
        {"id":"b","catalogId":2,"type":"visit_tiles","rarity":"rare",
        "value":10,"coinReward":50,"progress":5,"completed":false,"claimed":false},
        {"id":"c","catalogId":3,"type":"visit_new_tiles","rarity":"epic",
        "value":10,"coinReward":100,"progress":0,"completed":false,"claimed":false}]}
        """
    }

    @Test func unseenAndClaimableContributionsAreAdditive() async throws {
        let body = threeQuests()
        let context = try DailyQuestTestContext { _ in (body, 200) }
        await context.quests.load()
        #expect(context.quests.unseenCount == 3)
        #expect(context.quests.claimableCount == 1)
        #expect(context.quests.badgeCount == 4)
        #expect(context.quests.badgeAccessibilityValue == "3 new quests, 1 reward ready to claim")
        context.quests.setViewing(UUID(), visible: true)
        await context.quests.load()
        #expect(context.quests.unseenCount == 0)
        #expect(context.quests.badgeCount == 1)
    }

    @Test func backgroundRefreshNeverMarksQuestsSeen() async throws {
        let context = try DailyQuestTestContext()
        await context.quests.load()
        await context.quests.load()
        #expect(context.quests.unseenCount == 1)
        #expect(context.quests.badgeCount == 2)
    }

    @Test func dailyQuestScreenClearsUnseenButKeepsClaimableBadge() async throws {
        let context = try DailyQuestTestContext()
        await context.quests.load()
        #expect(context.quests.badgeCount == 2)
        let screen = DailyQuestsViewModel(questsService: context.quests, session: context.database.session,
                                         syncService: context.sync, service: context.service,
                                         profileService: context.profileService, tutorialQuests: context.tutorial)
        screen.setVisible(true)
        await screen.load(synchronize: false)
        #expect(screen.quests.count == 1)
        #expect(context.quests.badgeCount == 1)
        screen.setVisible(false)
    }

    @Test func viewedQuestsStaySeenAfterRecreatingTheService() async throws {
        let context = try DailyQuestTestContext()
        context.quests.setViewing(UUID(), visible: true)
        await context.quests.load()
        let relaunched = try DailyQuestTestContext(database: context.database)
        await relaunched.quests.load()
        #expect(relaunched.quests.unseenCount == 0)
        #expect(relaunched.quests.claimableCount == 1)
    }

    @Test func uncollectedDailyBoxAddsToBadge() async throws {
        let context = try DailyQuestTestContext()
        context.profile.save(try JSONDecoder().decode(ProfileSummary.self, from: Data(#"""
            {"coins":10,"dailyRewardAvailableAt":"2026-11-30T00:00:00Z",
            "stipendAvailableAt":"2026-12-02T00:00:00Z"}
            """#.utf8)))
        await context.quests.load()
        #expect(context.quests.badgeCount == 3)
        #expect(context.quests.badgeAccessibilityValue
            == "1 new quest, 1 reward ready to claim, daily box ready to open")
    }

    @Test func uncollectedBoxAndStipendBothAddToBadge() async throws {
        let context = try DailyQuestTestContext()
        context.profile.save(try JSONDecoder().decode(ProfileSummary.self, from: Data(#"""
            {"coins":10,"dailyRewardAvailableAt":"2026-11-30T00:00:00Z",
            "stipendAvailableAt":"2026-11-30T11:59:59Z"}
            """#.utf8)))
        await context.quests.load()
        #expect(context.quests.badgeCount == 4)
        #expect(context.quests.badgeAccessibilityValue
            == "1 new quest, 1 reward ready to claim, daily box ready to open, "
                + "daily stipend ready to collect")
    }

    @Test func collectedRewardsDoNotAddToBadge() async throws {
        let context = try DailyQuestTestContext()
        context.profile.save(try JSONDecoder().decode(ProfileSummary.self, from: Data(#"""
            {"coins":10,"dailyRewardAvailableAt":"2026-12-01T00:00:00Z",
            "stipendAvailableAt":"2026-12-01T00:00:00Z"}
            """#.utf8)))
        await context.quests.load()
        #expect(context.quests.badgeCount == 2)
    }

    @Test func claimedQuestsDoNotContributeToEitherCount() async throws {
        let context = try DailyQuestTestContext { _ in (DailyQuestTests.todayBody(claimed: true), 200) }
        await context.quests.load()
        #expect(context.quests.badgeCount == 0)
    }

    @Test func claimingViewedQuestClearsTheBadgeAndUpdatesWallet() async throws {
        let context = try DailyQuestTestContext { request in
            if request.url?.path == "/api/quests/claim" {
                return ("""
                {"credited":25,"coins":35,"totalEarnings":45,
                "today":\(DailyQuestTests.todayBody(claimed: true))}
                """, 200)
            }
            return (DailyQuestTests.todayBody(), 200)
        }
        context.quests.setViewing(UUID(), visible: true)
        await context.quests.load()
        #expect(context.quests.badgeCount == 1)
        let response = try await context.quests.claim(try #require(context.quests.quests.first))
        #expect(response?.credited == 25)
        #expect(context.quests.badgeCount == 0)
        #expect(context.profile.summary?.coins == 35)
    }

    @Test func failedLoadDoesNotMarkQuestsSeen() async throws {
        var fail = false
        let context = try DailyQuestTestContext { _ in
            if fail { throw URLError(.notConnectedToInternet) }
            return (DailyQuestTests.todayBody(), 200)
        }
        await context.quests.load()
        fail = true
        context.quests.setViewing(UUID(), visible: true)
        await context.quests.load()
        #expect(context.quests.errorMessage != nil)
        #expect(context.quests.unseenCount == 1)
        let stored = try await DailyQuestSeenStore(database: context.database).seenIDs(day: "2026-11-30")
        #expect(stored.isEmpty)
    }

    @Test func leavingBeforeAResponseArrivesDoesNotMarkItSeen() async throws {
        let gate = AccountRequestGate()
        let context = try DailyQuestTestContext { _ in
            await gate.suspend()
            return (DailyQuestTests.todayBody(), 200)
        }
        let viewer = UUID()
        context.quests.setViewing(viewer, visible: true)
        let task = Task { await context.quests.load() }
        await gate.waitUntilStarted()
        context.quests.setViewing(viewer, visible: false)
        await gate.release()
        await task.value
        #expect(context.quests.unseenCount == 1)
    }

    @Test func newDayBecomesUnseenAndExpiredCountsDisappearOffline() async throws {
        var body = DailyQuestTests.todayBody(progress: 0)
        var fail = false
        let context = try DailyQuestTestContext { _ in
            if fail { throw URLError(.notConnectedToInternet) }
            return (body, 200)
        }
        let viewer = UUID()
        context.quests.setViewing(viewer, visible: true)
        await context.quests.load()
        context.quests.setViewing(viewer, visible: false)
        fail = true
        let initial = context.quests.now()
        context.quests.now = { initial.addingTimeInterval(43_201) }
        await context.quests.tick()
        #expect(context.quests.hasExpired)
        #expect(context.quests.badgeCount == 0)
        fail = false
        body = DailyQuestTests.todayBody(day: "2026-12-01", progress: 0)
            .replacingOccurrences(of: "\"resetsAt\":\"2026-12-01", with: "\"resetsAt\":\"2026-12-02")
        await context.quests.load()
        #expect(context.quests.unseenCount == 1)
        #expect(context.quests.badgeCount == 1)
    }

    @Test func resetWhileViewingMarksTheNewDaySeen() async throws {
        var body = DailyQuestTests.todayBody(progress: 0)
        let context = try DailyQuestTestContext { _ in (body, 200) }
        context.quests.setViewing(UUID(), visible: true)
        await context.quests.load()
        body = DailyQuestTests.todayBody(day: "2026-12-01", progress: 0)
            .replacingOccurrences(of: "\"resetsAt\":\"2026-12-01", with: "\"resetsAt\":\"2026-12-02")
        let initial = context.quests.now()
        context.quests.now = { initial.addingTimeInterval(43_201) }
        await context.quests.tick()
        #expect(context.quests.today?.day == "2026-12-01")
        #expect(context.quests.unseenCount == 0)
        #expect(try await DailyQuestSeenStore(database: context.database)
            .seenIDs(day: "2026-12-01") == ["2026-12-01/common"])
    }

    @Test func failedResetRefreshIsThrottled() async throws {
        var reads = 0
        let context = try DailyQuestTestContext { _ in
            reads += 1
            if reads > 1 { throw URLError(.notConnectedToInternet) }
            return (DailyQuestTests.todayBody(), 200)
        }
        await context.quests.load()
        let initial = context.quests.now()
        context.quests.now = { initial.addingTimeInterval(43_201) }
        await context.quests.tick()
        await context.quests.tick()
        #expect(reads == 2)
        #expect(context.quests.badgeCount == 0)
        context.quests.now = { initial.addingTimeInterval(43_232) }
        await context.quests.tick()
        #expect(reads == 3)
    }

    @Test func cancelledResponseCannotPublishOrMarkSeen() async throws {
        let gate = AccountRequestGate()
        let context = try DailyQuestTestContext { _ in
            await gate.suspend()
            return (DailyQuestTests.todayBody(), 200)
        }
        context.quests.setViewing(UUID(), visible: true)
        let task = Task { await context.quests.load() }
        await gate.waitUntilStarted()
        task.cancel()
        await gate.release()
        await task.value
        #expect(context.quests.today == nil)
        #expect(!context.quests.isLoading)
        #expect(try await DailyQuestSeenStore(database: context.database).seenIDs(day: "2026-11-30").isEmpty)
    }

    @Test func logoutRejectsOldResponseAndSeenWrites() async throws {
        let gate = AccountRequestGate()
        let context = try DailyQuestTestContext { _ in
            await gate.suspend()
            return (DailyQuestTests.todayBody(), 200)
        }
        context.quests.setViewing(UUID(), visible: true)
        let task = Task { await context.quests.load() }
        await gate.waitUntilStarted()
        context.database.session.invalidate()
        context.quests.reset()
        try context.database.erase()
        context.database.session.activate()
        await gate.release()
        await task.value
        #expect(context.quests.today == nil)
        #expect(context.quests.badgeCount == 0)
        #expect(try await DailyQuestSeenStore(database: context.database).seenIDs(day: "2026-11-30").isEmpty)
    }

    @Test func simultaneousRefreshTriggersCoalesceIntoOneFollowup() async throws {
        let gate = AccountRequestGate()
        var reads = 0
        let context = try DailyQuestTestContext { _ in
            reads += 1
            if reads == 1 { await gate.suspend() }
            return (DailyQuestTests.todayBody(), 200)
        }
        let task = Task { await context.quests.refresh() }
        await gate.waitUntilStarted()
        await context.quests.refresh()
        await context.quests.refresh()
        #expect(reads == 1)
        await gate.release()
        await task.value
        #expect(reads == 2)
    }

    @Test func preClaimRefreshCannotUndoClaimedState() async throws {
        let gate = AccountRequestGate()
        var reads = 0
        let context = try DailyQuestTestContext { request in
            if request.url?.path == "/api/quests/claim" {
                return ("""
                {"credited":25,"coins":35,"totalEarnings":45,
                "today":\(DailyQuestTests.todayBody(claimed: true))}
                """, 200)
            }
            reads += 1
            if reads == 2 { await gate.suspend() }
            return (DailyQuestTests.todayBody(), 200)
        }
        await context.quests.load()
        let quest = try #require(context.quests.quests.first)
        let task = Task { await context.quests.load() }
        await gate.waitUntilStarted()
        _ = try await context.quests.claim(quest)
        await gate.release()
        await task.value
        #expect(context.quests.quests.first?.claimed == true)
        #expect(context.quests.badgeCount == 0)
    }
}
