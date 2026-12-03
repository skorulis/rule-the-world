import Foundation

nonisolated struct ManeuverCatalog: Sendable {
    let all: [ManeuverDefinition]
    private let byId: [Int: ManeuverDefinition]

    init(bundle: Bundle = .main) {
        let url = bundle.url(forResource: "powerups", withExtension: "json")
            ?? bundle.url(forResource: "powerups", withExtension: "json", subdirectory: "Regions")
        self.init(data: url.flatMap { try? Data(contentsOf: $0) })
    }

    init(data: Data?) {
        all = (data.flatMap { try? JSONDecoder().decode([ManeuverDefinition].self, from: $0) } ?? [])
            .filter { $0.type != .attack || ($0.squares == 1 && $0.bonus == 0 && ($0.battleStrength ?? 0) > 0) }
        byId = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    func definition(for id: Int) -> ManeuverDefinition? {
        byId[id]
    }
}
