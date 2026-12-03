import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct ProfileRequestTests {
    private func service(status: Int = 200, body: String, token: String? = "session-token") -> AuthenticatedService {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        if let token { tokens.save(token) }
        return AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            #expect(request.url?.path == "/api/me")
            #expect(request.httpMethod == "GET")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer session-token")
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        })
    }

    @Test func fetchesAuthenticatedProfileAndNumericIDs() async throws {
        let summary = try await service(body: """
            {"user":{"id":"u1"},"visited":10,"owned":5,
            "regions":[{"id":1159320355,"visited":10,"owned":5}]}
            """).fetchProfile()
        #expect(summary.visited == 10)
        #expect(summary.owned == 5)
        #expect(summary.regions.first?.id == 1159320355)
        #expect(summary.regions.first?.visited == 10)
        #expect(summary.regions.first?.owned == 5)
    }

    @Test func skipsMalformedRegionsWithoutDiscardingValidRows() async throws {
        let summary = try await service(body: """
            {"visited":10,"owned":5,"regions":[
            null, "bad", 42, {},
            {"id":1,"visited":2},
            {"id":0,"visited":1,"owned":0},
            {"id":-1,"visited":1,"owned":0},
            {"id":2,"visited":-1,"owned":0},
            {"id":3,"visited":1,"owned":-1},
            {"id":4,"visited":1,"owned":2},
            {"id":"5","visited":1,"owned":0},
            {"id":6,"visited":2,"owned":1},
            {"id":7,"visited":0,"owned":0}]}
            """).fetchProfile()
        #expect(summary.regions.map(\.id) == [6, 7])
        #expect(summary.visited == 10)
        #expect(summary.owned == 5)
    }

    @Test func missingOrInvalidFieldsAreAbsentAndRealZeroesSurvive() async throws {
        for body in [
            "{}", #"{"visited":null,"owned":null,"regions":null}"#,
            #"{"visited":-1,"owned":"bad","regions":{}}"#,
        ] {
            let summary = try await service(body: body).fetchProfile()
            #expect(summary.visited == nil)
            #expect(summary.owned == nil)
            #expect(summary.regions.isEmpty)
        }
        let zero = try await service(body: #"{"visited":0,"owned":0,"regions":[]}"#).fetchProfile()
        #expect(zero.visited == 0)
        #expect(zero.owned == 0)
        let partial = try await service(body: #"{"owned":3}"#).fetchProfile()
        #expect(partial.visited == nil)
        #expect(partial.owned == 3)
        let invalidOwned = try await service(body: #"{"visited":2,"owned":3}"#).fetchProfile()
        #expect(invalidOwned.visited == 2)
        #expect(invalidOwned.owned == nil)
    }

    @Test func decodesUserNameAndToleratesItsAbsence() async throws {
        let summary = try await service(body: #"{"user":{"id":"u1","name":"Alex"}}"#).fetchProfile()
        #expect(summary.userName == "Alex")
        for body in ["{}", #"{"user":{}}"#, #"{"user":null}"#, #"{"user":{"name":123}}"#] {
            let summary = try await service(body: body).fetchProfile()
            #expect(summary.userName == nil)
        }
    }

    @Test func decodesManeuverInventoryDroppingInvalidEntries() async throws {
        let summary = try await service(body: """
            {"visited":2,"owned":1,
            "powerups":{"1":2,"2":1}}
            """).fetchProfile()
        #expect(summary.powerups == [1: 2, 2: 1])
        let filtered = try await service(body: """
            {"powerups":{"1":2,"0":1,"-3":5,"x":1,"2":0,"3":-1}}
            """).fetchProfile()
        #expect(filtered.powerups == [1: 2])
        let absent = try await service(body: #"{"visited":1}"#).fetchProfile()
        #expect(absent.powerups.isEmpty)
    }

    @Test func decodesDailyRewardAvailabilityWithAndWithoutFractionalSeconds() async throws {
        let fractional = try await service(body: #"{"dailyRewardAvailableAt":"2026-11-24T00:00:00.000Z"}"#)
            .fetchProfile()
        #expect(fractional.dailyRewardAvailableAt == Date(timeIntervalSince1970: 1_795_478_400))
        let whole = try await service(body: #"{"dailyRewardAvailableAt":"2026-11-23T15:30:00Z"}"#).fetchProfile()
        #expect(whole.dailyRewardAvailableAt == Date(timeIntervalSince1970: 1_795_447_800))
    }

    @Test func missingOrInvalidDailyRewardAvailabilityIsNil() async throws {
        for body in [
            "{}", #"{"dailyRewardAvailableAt":null}"#, #"{"dailyRewardAvailableAt":"tomorrow"}"#,
            #"{"dailyRewardAvailableAt":123}"#,
        ] {
            let summary = try await service(body: body).fetchProfile()
            #expect(summary.dailyRewardAvailableAt == nil)
        }
    }

    @Test func decodesRankingsSkippingMalformedEntries() async throws {
        let summary = try await service(body: #"""
            {"rankings":[null,"bad",{},
            {"id":0,"type":"country","number":1},
            {"id":1,"type":"country","number":0},
            {"id":1,"type":"unknown","number":1},
            {"id":1159320355,"type":"country","number":13},
            {"id":2,"type":"state","number":3},
            {"id":3,"type":"suburb","number":4}]}
            """#).fetchProfile()
        #expect(summary.rankings.map(\.id) == [1159320355, 2, 3])
        #expect(summary.rankings.map(\.number) == [13, 3, 4])
        #expect(summary.rankings.map(\.type) == ["country", "state", "suburb"])
    }

    @Test func decodesRankingsWhenOwnershipExceedsVisits() async throws {
        let summary = try await service(body: #"""
            {"rankings":[
            {"id":1,"owned":16,"number":19,"type":"global","visited":15},
            {"id":1159320355,"owned":14,"number":13,"type":"country","visited":14},
            {"id":9000108033078,"owned":14,"number":3,"type":"suburb","visited":14}]}
            """#).fetchProfile()
        #expect(summary.rankings.map(\.type) == ["global", "country", "suburb"])
        #expect(summary.rankings.first?.owned == 16)
        #expect(summary.rankings.first?.visited == 15)
    }

    @Test func rankingsStillRejectNegativeCounts() async throws {
        let summary = try await service(body: #"""
            {"rankings":[
            {"id":1,"type":"global","number":19,"owned":-1,"visited":15},
            {"id":1,"type":"global","number":19,"owned":16,"visited":-1}]}
            """#).fetchProfile()
        #expect(summary.rankings.isEmpty)
    }

    @Test func absentOrInvalidRankingsAreEmpty() async throws {
        for body in ["{}", #"{"rankings":null}"#, #"{"rankings":{}}"#] {
            let summary = try await service(body: body).fetchProfile()
            #expect(summary.rankings.isEmpty)
        }
    }

    @Test func rejectsFailedOrMalformedResponses() async {
        for (status, body) in [(401, "{}"), (500, "{}"), (200, "not json"), (200, "[]")] {
            await #expect(throws: (any Error).self) {
                _ = try await service(status: status, body: body).fetchProfile()
            }
        }
    }

    @Test func requiresStoredToken() async {
        await #expect(throws: URLError.self) {
            _ = try await service(body: "{}", token: nil).fetchProfile()
        }
    }
}
