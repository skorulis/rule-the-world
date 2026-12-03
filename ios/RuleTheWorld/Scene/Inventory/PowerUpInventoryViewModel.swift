import Foundation
import Knit
import KnitMacros
import MapKit
import Observation

@Observable
@MainActor
final class PowerUpInventoryViewModel {
    struct Item: Identifiable {
        let id: Int
        let definition: PowerUpDefinition
        let count: Int

        var name: String { definition.displayName }
        var rarity: Rarity { definition.rarity }
        var detail: String { definition.formattedDescription }
    }

    private let service: AuthenticatedService
    private let profileService: ProfileService
    private let catalog: PowerUpCatalog
    private let store: HexInfoStore
    private let grid: HexGridService
    private let analytics: AnalyticsService
    private(set) var items: [Item] = []
    private(set) var isConsuming = false
    private(set) var message: String?
    var selectedItemID: Int? {
        didSet {
            if selectedItemID != oldValue { refreshPreview() }
        }
    }
    private(set) var activationID = UUID()
    private(set) var activatedItemID: Int?
    private(set) var mapEffect: PowerUpEffect?
    private var showsMapEffects = true

    func setMapEffectsVisible(_ visible: Bool) {
        showsMapEffects = visible
        if !visible { mapEffect = nil }
    }

    var selectedItem: Item? {
        items.first { $0.id == selectedItemID }
    }

    var selectedAffectedCellCount: Int {
        guard let item = selectedItem, mapIsAtHexResolution, let window = mapWindowProvider() else { return 0 }
        let viable = viableCells(in: window, for: item.definition.type, infos: store.cachedInfos)
        return min(item.definition.squares, viable.count)
    }

    var activationButtonTitle: String {
        let type = selectedItem?.definition.type.displayName ?? "Use"
        let count = selectedAffectedCellCount
        return "\(type) \(count) \(count == 1 ? "tile" : "tiles")"
    }

    func consumeSelected() async {
        guard let item = selectedItem else { return }
        await consume(item: item)
    }

    private func reconcileInventory(_ powerups: [String: Int]) {
        items = items.compactMap { entry in
            let count = powerups[String(entry.id)] ?? 0
            return count > 0 ? Item(id: entry.id, definition: entry.definition, count: count) : nil
        }
        reconcileSelection()
    }

    private func reconcileSelection() {
        if selectedItem == nil { selectedItemID = nil }
    }

    /// Supplies the base-resolution cells covering the map's visible window, or
    /// nil when the map isn't showing individual hexes. Wired by the map view.
    var mapWindowProvider: () -> [HexCell]? = { nil }

    /// Supplies the coordinate at the center of the map's visible window.
    /// Wired by the map view; targets are chosen nearest this point.
    var mapCenterProvider: () -> CLLocationCoordinate2D? = { nil }

    /// Whether the map is at base hex resolution, kept in sync by the map view
    /// so `canUse` stays observable while this sheet is presented.
    var mapIsAtHexResolution = false {
        didSet {
            if mapIsAtHexResolution != oldValue { refreshPreview() }
        }
    }

    @Resolvable<Resolver>
    init(
        service: AuthenticatedService,
        profileService: ProfileService,
        catalog: PowerUpCatalog,
        store: HexInfoStore,
        grid: HexGridService = HexGridService(),
        analytics: AnalyticsService? = nil
    ) {
        self.analytics = analytics ?? AnalyticsService()
        self.service = service
        self.profileService = profileService
        self.catalog = catalog
        self.store = store
        self.grid = grid
    }

    var totalCount: Int {
        items.reduce(0) { $0 + $1.count }
    }

    /// Power-ups target hexes in the visible window, so they only work while
    /// the map shows base-resolution hexes.
    var canUse: Bool {
        mapIsAtHexResolution && mapWindowProvider() != nil
    }

    func load() async {
        if items.isEmpty, let cached = profileService.cachedSummary {
            apply(cached)
        }
        guard let summary = try? await profileService.fetchProfile(), !Task.isCancelled else { return }
        apply(summary)
    }

    private func apply(_ summary: ProfileSummary) {
        items = summary.powerups
            .compactMap { id, count in
                guard count > 0, let definition = catalog.definition(for: id) else { return nil }
                return Item(id: id, definition: definition, count: count)
            }
            .sorted { $0.rarity != $1.rarity
                ? $0.rarity < $1.rarity
                : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        reconcileSelection()
    }

    /// Cells in `window` eligible for `type`, based on locally cached hex info.
    private func viableCells(in window: [HexCell], for type: PowerUpType, infos: [HexCell: HexInfo]) -> [HexCell] {
        window.filter { cell in
            let info = infos[cell]
            let userScore = info?.userVisit?.score ?? 0
            let rivalScore = info?.totals?.rivalScore ?? 0
            switch type {
            case .attack:
                return rivalScore > 0 && rivalScore >= userScore
            case .defend:
                return userScore > 0 && userScore > rivalScore
            case .explore:
                return (info?.userVisit?.total ?? 0) == 0
            }
        }
    }

    /// The coordinate power-ups aim at: the center of the visible window, or
    /// the centroid of the window's cells when no center provider is wired.
    private func targetCenter(in window: [HexCell]) -> CLLocationCoordinate2D? {
        if let center = mapCenterProvider() { return center }
        let centers = window.compactMap { grid.center(of: $0) }
        guard !centers.isEmpty else { return nil }
        return CLLocationCoordinate2D(
            latitude: centers.map(\.latitude).reduce(0, +) / Double(centers.count),
            longitude: centers.map(\.longitude).reduce(0, +) / Double(centers.count)
        )
    }

    /// Deterministically picks the viable cells nearest `center` so the
    /// previewed highlight matches what activation will hit.
    private func selectTargets(_ viable: [HexCell], near center: CLLocationCoordinate2D?, count: Int) -> [HexCell] {
        guard let target = center.map(MKMapPoint.init) else { return [] }
        let cellDistances: [(HexCell, CLLocationDistance)] = viable
            .map { cell in
                guard let point = grid.center(of: cell).map(MKMapPoint.init) else {
                    return (cell, .greatestFiniteMagnitude)
                }
                let distance = point.distance(to: target) ?? .greatestFiniteMagnitude
                return (cell, distance)
            }

        return cellDistances
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.rawValue < $1.0.rawValue }
            .prefix(count)
            .map(\.0)
    }

    /// Called by the map view when the camera moves so the target highlight
    /// tracks the tiles currently nearest the center of the screen.
    func cameraMoved() {
        refreshPreview()
    }

    /// Recomputes the dashed target highlight shown while a power-up is
    /// selected. Preview targets are deterministic, so activation hits the
    /// same tiles unless their scores changed in the meantime.
    private func refreshPreview() {
        guard !isConsuming, mapEffect?.phase != .pending else { return }
        if let effect = mapEffect, effect.phase == .confirmed,
           !effect.isExpired(at: .now, reduceMotion: false) { return }
        guard let item = selectedItem, mapIsAtHexResolution,
              let window = mapWindowProvider() else {
            if mapEffect?.phase == .preview { mapEffect = nil }
            return
        }
        let viable = viableCells(in: window, for: item.definition.type, infos: store.cachedInfos)
        let targets = selectTargets(viable, near: targetCenter(in: window), count: item.definition.squares)
        let preview = targets.isEmpty ? nil : PowerUpEffect(
            id: UUID(), type: item.definition.type, rarity: item.rarity,
            bonus: item.definition.bonus, cells: targets, phase: .preview, startedAt: .now
        )
        if mapEffect != preview { mapEffect = preview }
    }

    func consume(item: Item) async {
        let accountID = store.session.id
        guard store.session.isCurrent(accountID), !isConsuming,
              let item = items.first(where: { $0.id == item.id }), item.count > 0 else { return }
        message = nil
        guard mapIsAtHexResolution, let window = mapWindowProvider() else {
            message = "Zoom in until tiles appear to use power-ups."
            return
        }
        let generation = analytics.generation
        var tileCount: Int?
        func track(_ outcome: AnalyticsOutcome, failure: AnalyticsFailure? = nil) {
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            analytics.capture(.action(.powerUp, outcome, itemID: item.id, tileCount: tileCount,
                                      failure: failure, itemType: item.definition.type, rarity: item.rarity),
                              generation: generation)
        }
        isConsuming = true
        defer {
            isConsuming = false
            if mapEffect?.phase == .pending { mapEffect = nil }
            refreshPreview()
        }
        do {
            let infos = try await store.infos(for: window)
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            let viable = viableCells(
                in: window, for: item.definition.type,
                infos: Dictionary(infos.map { ($0.cell, $0) }, uniquingKeysWith: { first, _ in first })
            )
            let targets = selectTargets(
                viable, near: targetCenter(in: window), count: item.definition.squares
            )
            guard !targets.isEmpty else {
                message = "No viable tiles in view — \(item.name) was not used."
                return
            }
            try Task.checkCancellation()
            tileCount = targets.count
            track(.attempted)
            let effect = PowerUpEffect(
                id: UUID(), type: item.definition.type, rarity: item.rarity,
                bonus: item.definition.bonus, cells: targets, startedAt: .now
            )
            if showsMapEffects { mapEffect = effect }
            let previous = try await store.applyPowerUp(bonus: Double(item.definition.bonus), to: targets)
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            do {
                let response = try await service.consumePowerUp(id: item.id, cells: targets)
                guard !Task.isCancelled, store.session.isCurrent(accountID) else { return }
                try await store.restore(response.visits)
                guard store.session.isCurrent(accountID) else { return }
                reconcileInventory(response.powerups)
                if showsMapEffects && mapEffect?.id == effect.id && !Task.isCancelled {
                    mapEffect = effect.confirmed()
                }
                activatedItemID = item.id
                activationID = UUID()
                track(.succeeded)
            } catch {
                guard store.session.isCurrent(accountID) else { return }
                try? await store.undoPowerUp(previous: previous, for: targets)
                throw error
            }
        } catch let error as ConsumePowerUpFailure {
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            if tileCount != nil { track(.failed, failure: .rejected) }
            message = error.error
        } catch {
            guard store.session.isCurrent(accountID), !Task.isCancelled, !(error is CancellationError) else { return }
            if tileCount != nil { track(.failed, failure: AnalyticsFailure(error: error)) }
            message = "Couldn't use \(item.name)."
        }
    }
}
