import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class EventLogViewModel {
    struct Item: Identifiable {
        let id: Int
        let timestamp: Date?
        let text: String
        let icon: String?
        let systemIcon: String?
        let rarity: Rarity?
    }

    struct Section: Identifiable {
        let date: Date?
        var items: [Item]

        var id: Date { date ?? .distantPast }
    }

    private let service: AuthenticatedService
    private let session: AccountSession
    private let accountID: UUID?
    private let catalog: RankCatalog
    private let regionNames: RegionNameCatalog
    private(set) var items: [Item] = []
    private(set) var sections: [Section] = []
    private(set) var isLoading = false
    private(set) var hasLoaded = false
    private(set) var message: String?

    @Resolvable<Resolver>
    init(service: AuthenticatedService, session: AccountSession,
         catalog: RankCatalog, regionNames: RegionNameCatalog) {
        self.service = service
        self.session = session
        self.accountID = session.id
        self.catalog = catalog
        self.regionNames = regionNames
    }

    func load() async {
        guard !isLoading, session.isActive, session.isCurrent(accountID) else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let events = try await service.fetchEvents()
            guard session.isActive, session.isCurrent(accountID), !Task.isCancelled else { return }
            items = events.map(describe)
            sections = Self.groupByDay(items)
            hasLoaded = true
            message = nil
        } catch {
            guard session.isActive, session.isCurrent(accountID), !Task.isCancelled else { return }
            hasLoaded = true
            message = "Couldn't load your activity. Please try again."
        }
    }

    private static func groupByDay(_ items: [Item]) -> [Section] {
        var sections: [Section] = []
        for item in items {
            let day = item.timestamp.map { Calendar.current.startOfDay(for: $0) }
            if let last = sections.indices.last, sections[last].date == day {
                sections[last].items.append(item)
            } else {
                sections.append(Section(date: day, items: [item]))
            }
        }
        return sections
    }

    private func describe(_ event: PlayerEvent) -> Item {
        switch event.payload {
        case let .rankChange(direction, rank, regionType, regionId):
            let definition = catalog.definition(for: rank, type: regionType)
            let name = definition?.name ?? "Rank #\(rank)"
            let region = regionType == "global"
                ? "the World"
                : regionNames.name(for: regionId) ?? "a \(regionType)"
            let verb = direction == .gained ? "gained" : "lost"
            return Item(
                id: event.id,
                timestamp: event.createdAt,
                text: "You have \(verb) the rank of \(name) in \(region)",
                icon: definition?.icon,
                systemIcon: nil,
                rarity: definition?.rarity
            )
        case let .auth(action):
            return Item(
                id: event.id,
                timestamp: event.createdAt,
                text: action == .signUp ? "You signed up" : "You logged in",
                icon: nil,
                systemIcon: "person.crop.circle.badge.checkmark",
                rarity: nil
            )
        case let .stipend(amount):
            return Item(
                id: event.id,
                timestamp: event.createdAt,
                text: "You collected your daily stipend of \(amount) coins",
                icon: nil,
                systemIcon: "dollarsign.circle.fill",
                rarity: nil
            )
        case .unknown:
            return Item(id: event.id, timestamp: event.createdAt, text: event.message,
                        icon: nil, systemIcon: nil, rarity: nil)
        }
    }
}
