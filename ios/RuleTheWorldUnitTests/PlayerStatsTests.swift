import Foundation
import Testing
@testable import RuleTheWorld

struct PlayerStatsTests {
    private func decode(_ json: String) throws -> PlayerStats {
        try JSONDecoder().decode(PlayerStats.self, from: Data(json.utf8))
    }

    @Test func decodesFullPayload() throws {
        let stats = try decode("""
            {"player":{"daysPlayed":12,"totalVisits":340,"coinsEarned":1250,"boxesPurchased":3,
            "memberSince":"2026-01-15T08:30:00.000Z","currentStreak":4,
            "regionsVisited":{"suburb":8,"state":2,"country":1}},
            "game":{"totalPlayers":57,"totalTilesVisited":12040}}
            """)
        #expect(stats.daysPlayed == 12)
        #expect(stats.totalVisits == 340)
        #expect(stats.coinsEarned == 1250)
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

    @Test func toleratesMissingSections() throws {
        let stats = try decode("{}")
        #expect(stats.daysPlayed == nil)
        #expect(stats.totalPlayers == nil)
        #expect(stats.regionsVisited.suburb == 0)
    }
}
