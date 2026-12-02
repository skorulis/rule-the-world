import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class TerritoriesViewModel {
    struct Item: Identifiable {
        let id: String
        let number: Int
        let type: String
        let ranks: [RankDefinition]
        let name: String
        let icon: String?
        let rarity: Rarity?
        let regionName: String
        let detail: String?
        let visited: Int?
        let owned: Int?
        let stipend: Int?
    }

    private let profileService: ProfileService
    private let catalog: RankCatalog
    private let regionNames: RegionNameCatalog
    private(set) var items: [Item] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var message: String?

    @Resolvable<Resolver>
    init(profileService: ProfileService, catalog: RankCatalog, regionNames: RegionNameCatalog) {
        self.profileService = profileService
        self.catalog = catalog
        self.regionNames = regionNames
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        if items.isEmpty, let cached = profileService.cachedSummary {
            apply(cached)
            hasLoaded = true
        }
        do {
            let summary = try await profileService.fetchProfile()
            guard !Task.isCancelled else { return }
            apply(summary)
            hasLoaded = true
            message = nil
        } catch {
            guard !Task.isCancelled else { return }
            message = "Couldn't load your territories. Please try again."
        }
    }

    private func apply(_ summary: ProfileSummary) {
        var seen: Set<String> = []
        items = summary.rankings.sorted { $0.number < $1.number }.compactMap { ranking -> Item? in
            let id = "\(ranking.type):\(ranking.id)"
            guard seen.insert(id).inserted else { return nil }
            let definition = catalog.definition(for: ranking.number, type: ranking.type)
            let regionName = ranking.type == "global" ? "World" : (regionNames.name(for: ranking.id) ?? "Region #\(ranking.id)")
            return Item(
                id: id,
                number: ranking.number,
                type: ranking.type,
                ranks: catalog.definitions(for: ranking.type),
                name: definition.map { "\(qualifier(for: ranking, regionName: regionName)) \($0.name)" }
                    ?? "Rank #\(ranking.number)",
                icon: definition?.icon,
                rarity: definition?.rarity,
                regionName: regionName,
                detail: definition?.description,
                visited: ranking.visited,
                owned: ranking.owned,
                stipend: definition?.stipend
            )
        }.sorted { left, right in
            if left.number != right.number { return left.number < right.number }
            let comparison = left.regionName.localizedStandardCompare(right.regionName)
            return comparison == .orderedSame ? left.id < right.id : comparison == .orderedAscending
        }
    }

    private func qualifier(for ranking: ProfileSummary.Ranking, regionName: String) -> String {
        switch ranking.type {
        case "global": "World"
        case "country": regionNames.demonym(for: ranking.id) ?? regionName
        default: regionName
        }
    }
}
