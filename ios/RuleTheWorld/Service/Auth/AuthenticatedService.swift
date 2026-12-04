import ASKCore
import Foundation

final class AuthenticatedService: HTTPService {
    private let tokenStore: AuthTokenStore

    init(
        tokenStore: AuthTokenStore,
        baseURL: String? = "http://localhost:3001",
        urlSession: URLSessionProtocol = URLSession(configuration: {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 240
            return config
        }())
    ) {
        self.tokenStore = tokenStore
        super.init(baseURL: baseURL, logger: .init(level: .full), urlSession: urlSession)
    }

    func fetchProfile() async throws -> ProfileSummary {
        try await execute(request: ProfileRequest())
    }

    func fetchLeaderboards() async throws -> GlobalLeaderboards {
        try await execute(request: LeaderboardsRequest())
    }

    func fetchStats() async throws -> PlayerStats {
        try await execute(request: StatsRequest())
    }

    func fetchEvents() async throws -> [PlayerEvent] {
        try await execute(request: EventLogRequest()).events
    }

    func addMoney() async throws -> AddMoneyResponse {
        try await execute(request: AddMoneyRequest())
    }

    #if DEBUG
    func resetTutorialQuests() async throws -> ResetTutorialQuestsResponse {
        try await execute(request: ResetTutorialQuestsRequest())
    }
    #endif

    func fetchTutorialQuests() async throws -> TutorialQuestResponse {
        try await execute(request: TutorialQuestRequest())
    }

    func claimTutorialQuest(questId: Int) async throws -> TutorialQuestClaimResponse {
        try await execute(request: ClaimTutorialQuestRequest(questId: questId))
    }

    func fetchToday() async throws -> TodayResponse {
        try await execute(request: TodayRequest())
    }

    func claimQuest(day: String, questId: String) async throws -> QuestClaimResponse {
        try await execute(request: ClaimQuestRequest(day: day, questId: questId))
    }

    func claimDailyReward() async throws -> DailyRewardResponse {
        try await execute(request: DailyRewardRequest())
    }

    func collectStipend() async throws -> StipendResponse {
        try await execute(request: StipendRequest())
    }

    func battlePreview(cell: HexCell) async throws -> BattlePreview {
        try await execute(request: BattlePreviewRequest(cell: cell))
    }

    func consumeManeuver(
        id: Int, cells: [HexCell], battle: BattleDiagnostics? = nil
    ) async throws -> ConsumeManeuverResponse {
        try await execute(request: ConsumeManeuverRequest(maneuver: id, cells: cells, battle: battle))
    }

    func purchaseLootBox(id: Int, count: Int) async throws -> LootBoxPurchaseResponse {
        try await execute(request: PurchaseLootBoxRequest(box: id, count: count))
    }

    func deleteAccount() async throws -> DeleteAccountResponse {
        try await execute(request: DeleteAccountRequest())
    }

    func fetchVisits() async throws -> [HexInfo] {
        try await execute(request: VisitDownloadRequest())
    }

    func registerDeviceToken(token: String, environment: String, enabled: Bool? = nil) async throws {
        _ = try await execute(request: try RegisterDeviceTokenRequest(
            token: token, environment: environment, enabled: enabled
        ))
    }

    func sendTestPush() async throws -> TestPushResponse {
        try await execute(request: TestPushRequest())
    }

    func unregisterDeviceToken(token: String, authToken: String) async throws {
        _ = try await execute(request: try UnregisterDeviceTokenRequest(token: token, authToken: authToken))
    }

    override func modify(request: inout URLRequest) throws {
        try super.modify(request: &request)
        guard request.value(forHTTPHeaderField: "Authorization") == nil else { return }
        guard let token = tokenStore.token else {
            throw URLError(.userAuthenticationRequired)
        }
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
}
