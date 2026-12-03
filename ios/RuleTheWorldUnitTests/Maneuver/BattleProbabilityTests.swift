import Foundation
import Testing
@testable import RuleTheWorld

private final class BattleFixtureBundle {}

struct BattleProbabilityTests {
    private struct Fixture: Decodable {
        let strength: Int
        let attackerScore: Double
        let defenderScore: Double
        let attackerNeighbors: Int
        let defenderNeighbors: Int
        let expected: Int

        var inputs: BattleInputs {
            BattleInputs(attackerScore: attackerScore, defenderScore: defenderScore,
                         attackerNeighbors: attackerNeighbors, defenderNeighbors: defenderNeighbors)
        }
    }

    @Test func matchesSharedServerVectors() throws {
        let url = try #require(Bundle(for: BattleFixtureBundle.self)
            .url(forResource: "battle-probability-fixtures", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let fixtures = try JSONDecoder().decode([Fixture].self, from: data)
        #expect(!fixtures.isEmpty)
        for fixture in fixtures {
            let probability = BattleProbability.basisPoints(strength: fixture.strength, inputs: fixture.inputs)
            #expect(probability == fixture.expected)
        }
    }

    @Test func invalidInputsHaveNoDisplayableProbability() {
        #expect(BattleProbability.basisPoints(strength: 0, inputs: BattleInputs(
            attackerScore: 0, defenderScore: 1, attackerNeighbors: 0, defenderNeighbors: 0
        )) == nil)
        #expect(BattleProbability.basisPoints(strength: 6, inputs: BattleInputs(
            attackerScore: .nan, defenderScore: 1, attackerNeighbors: 0, defenderNeighbors: 0
        )) == nil)
        #expect(BattleProbability.basisPoints(strength: 6, inputs: BattleInputs(
            attackerScore: 0, defenderScore: 1, attackerNeighbors: 4, defenderNeighbors: 3
        )) == nil)
    }

    @Test func decodesBattleCatalogAndRejectsInvalidBattleEntries() {
        let valid = Data(#"[{"id":10,"type":"attack","rarity":"common","bonus":0,"squares":1,"battleStrength":6,"description":"Battle"}]"#.utf8)
        let definition = ManeuverCatalog(data: valid).definition(for: 10)
        #expect(definition?.type == .attack)
        #expect(definition?.battleStrength == 6)
        #expect(definition?.displayName == "Common Attack")
        #expect(definition?.bonus == 0)
        #expect(definition?.squares == 1)
        let invalid = Data(#"[{"id":10,"type":"attack","rarity":"common","bonus":0,"squares":2,"description":"Battle"}]"#.utf8)
        #expect(ManeuverCatalog(data: invalid).all.isEmpty)
    }
}
