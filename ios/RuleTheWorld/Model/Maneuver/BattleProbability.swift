import Foundation

nonisolated struct BattleInputs: Codable, Equatable, Sendable {
    let attackerScore: Double
    let defenderScore: Double
    let attackerNeighbors: Int
    let defenderNeighbors: Int
}

nonisolated enum BattleProbability {
    static let formulaVersion = 1

    static func basisPoints(strength: Int, inputs: BattleInputs) -> Int? {
        let attack = inputs.attackerNeighbors
        let defense = inputs.defenderNeighbors
        guard strength > 0, inputs.attackerScore.isFinite, inputs.attackerScore >= 0,
              inputs.defenderScore.isFinite, inputs.defenderScore >= 0,
              (0...6).contains(attack), (0...6).contains(defense), attack + defense <= 6 else { return nil }
        let numerator = Double(strength) * pow(4, Double(attack)) * pow(3, Double(defense))
        let gap = max(0, inputs.defenderScore - inputs.attackerScore)
        let opposition = gap * pow(3, Double(attack)) * pow(4, Double(defense))
        return Int((min(0.99, max(0.05, numerator / (numerator + opposition))) * 10000).rounded())
    }
}

nonisolated struct BattleDiagnostics: Encodable, Sendable {
    let probabilityBasisPoints: Int
    var formulaVersion = BattleProbability.formulaVersion
}
