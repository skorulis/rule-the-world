import Foundation
import Testing
@testable import RuleTheWorld

struct PlayerStatsTests {
    private func decode(_ json: String) throws -> PlayerStats {
        try JSONDecoder().decode(PlayerStats.self, from: Data(json.utf8))
    }

    @Test func decodesFullPayload() throws {
        let stats = try decode("""
            {"player":{"daysPlayed":12,"totalVisits":340,"troops":275.5,"coinsEarned":1250,
            "stipendCoinsEarned":200,"boxesPurchased":3,
            "memberSince":"2026-01-15T08:30:00.000Z","currentStreak":4,
            "regionsVisited":{"suburb":8,"state":2,"country":1}},
            "game":{"totalPlayers":57,"totalTilesVisited":12040,"totalTroops":18450.75}}
            """)
        #expect(stats.daysPlayed == 12)
        #expect(stats.totalVisits == 340)
        #expect(stats.troops == 275.5)
        #expect(stats.totalTroops == 18450.75)
        #expect(stats.coinsEarned == 1250)
        #expect(stats.stipendCoinsEarned == 200)
        #expect(stats.boxesPurchased == 3)
        #expect(stats.memberSince == Date(timeIntervalSince1970: 1_768_465_800))
        #expect(stats.currentStreak == 4)
        #expect(stats.regionsVisited.suburb == 8)
        #expect(stats.regionsVisited.state == 2)
        #expect(stats.regionsVisited.country == 1)
        #expect(stats.totalPlayers == 57)
        #expect(stats.totalTilesVisited == 12040)
    }

    @Test func dropsNegativeAndMissingValues() throws {
        let stats = try decode("""
            {"player":{"daysPlayed":-1,"totalVisits":-5,"memberSince":"not a date",
            "regionsVisited":{"suburb":-1,"state":2,"country":1}},
            "game":{}}
            """)
        #expect(stats.daysPlayed == nil)
        #expect(stats.totalVisits == nil)
        #expect(stats.memberSince == nil)
        #expect(stats.coinsEarned == nil)
        #expect(stats.regionsVisited.suburb == 0)
        #expect(stats.regionsVisited.state == 0)
        #expect(stats.regionsVisited.country == 0)
        #expect(stats.totalPlayers == nil)
        #expect(stats.totalTilesVisited == nil)
    }

    @Test func validatesStipendCoinTotals() throws {
        #expect(try decode(#"{"player":{"stipendCoinsEarned":0}}"#).stipendCoinsEarned == 0)
        #expect(try decode(#"{"player":{"stipendCoinsEarned":-1}}"#).stipendCoinsEarned == nil)
        #expect(try decode(#"{"player":{"stipendCoinsEarned":"invalid"}}"#).stipendCoinsEarned == nil)
        #expect(try decode("{}").stipendCoinsEarned == nil)
    }

    @Test func validatesTroopTotals() throws {
        let negative = try decode("""
            {"player":{"troops":-1},"game":{"totalTroops":-0.5}}
            """)
        #expect(negative.troops == nil)
        #expect(negative.totalTroops == nil)
        let malformed = try decode("""
            {"player":{"troops":"invalid"},"game":{"totalTroops":null}}
            """)
        #expect(malformed.troops == nil)
        #expect(malformed.totalTroops == nil)
        let zero = try decode("""
            {"player":{"troops":0},"game":{"totalTroops":0}}
            """)
        #expect(zero.troops == 0)
        #expect(zero.totalTroops == 0)
    }

    @Test func toleratesMissingSections() throws {
        let stats = try decode("{}")
        #expect(stats.troops == nil)
        #expect(stats.totalTroops == nil)
        #expect(stats.daysPlayed == nil)
        #expect(stats.totalPlayers == nil)
        #expect(stats.regionsVisited.suburb == 0)
    }
}
