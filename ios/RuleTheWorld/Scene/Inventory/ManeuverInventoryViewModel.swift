import Foundation
import Knit
import KnitMacros
import MapKit
import Observation

@Observable
@MainActor
final class ManeuverInventoryViewModel {
    struct Item: Identifiable {
        let id: Int
        let definition: ManeuverDefinition
        let count: Int

        var name: String { definition.displayName }
        var rarity: Rarity { definition.rarity }
        var detail: String { definition.formattedDescription }
    }

    private let service: AuthenticatedService
    private let profileService: ProfileService
    private let catalog: ManeuverCatalog
    private let store: HexInfoStore
    private let grid: HexGridService
    private let analytics: AnalyticsService
    private(set) var items: [Item] = []
    private(set) var isConsuming = false
    private(set) var message: String?
    var selectedItemID: Int? {
        didSet {
            if selectedItemID != oldValue {
                clearBattlePreview()
                refreshPreview()
            }
        }
    }
    private(set) var activationID = UUID()
    private(set) var activatedItemID: Int?
    private(set) var mapEffect: ManeuverEffect?
    private var showsMapEffects = true
    private var battlePreviewTask: Task<Void, Never>?
    private var battlePreviewKey: BattlePreviewKey?
    private var battlePreviewDate: Date?
    private(set) var battlePreview: BattlePreview?
    private(set) var battlePreviewStatus: String?

    private struct BattlePreviewKey: Equatable {
        let accountID: UUID?
        let itemID: Int
        let cell: HexCell
    }

    var battleMapInfos: [HexCell: HexInfo] {
        selectedItem?.definition.type == .attack ? store.cachedInfos : [:]
    }

    var battleProbabilityBasisPoints: Int? {
        guard let item = selectedItem, item.definition.type == .attack,
              let strength = item.definition.battleStrength,
              let preview = battlePreview, preview.eligible,
              preview.formulaVersion == BattleProbability.formulaVersion,
              battlePreviewKey?.itemID == item.id,
              store.session.isCurrent(battlePreviewKey?.accountID) else { return nil }
        return BattleProbability.basisPoints(strength: strength, inputs: preview.inputs)
    }

    var battleStatusText: String? {
        guard selectedItem?.definition.type == .attack else { return nil }
        return battlePreviewStatus
    }

    func mapDataChanged() {
        guard !isConsuming else { return }
        clearBattlePreview()
        refreshPreview()
    }

    private func clearBattlePreview() {
        battlePreviewTask?.cancel()
        battlePreviewTask = nil
        battlePreviewKey = nil
        battlePreview = nil
        battlePreviewDate = nil
        battlePreviewStatus = nil
    }

    func setMapEffectsVisible(_ visible: Bool) {
        showsMapEffects = visible
        if !visible {
            mapEffect = nil
            clearBattlePreview()
        } else {
            refreshPreview()
        }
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
        if selectedItem?.definition.type == .attack,
           let chance = battleProbabilityBasisPoints {
            return "\(type) \(Int((Double(chance) / 100).rounded()))%"
        }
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
        catalog: ManeuverCatalog,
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

    /// Maneuvers target hexes in the visible window, so they only work while
    /// the map shows base-resolution hexes.
    var canUse: Bool {
        mapIsAtHexResolution && mapWindowProvider() != nil &&
            (selectedItem?.definition.type != .attack || battleProbabilityBasisPoints != nil)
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
    private func viableCells(in window: [HexCell], for type: ManeuverType, infos: [HexCell: HexInfo]) -> [HexCell] {
        window.filter { cell in
            let info = infos[cell]
            let userScore = info?.userVisit?.score ?? 0
            let rivalScore = info?.totals?.rivalScore ?? 0
            switch type {
            case .infiltrate, .attack:
                return rivalScore > 0 && rivalScore >= userScore
            case .defend:
                return userScore > 0 && userScore > rivalScore
            case .explore:
                return userScore < 1 && rivalScore < 1
            }
        }
    }

    /// The coordinate maneuvers aim at: the center of the visible window, or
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
                let distance = point.distance(to: target)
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

    /// Recomputes the dashed target highlight shown while a maneuver is
    /// selected. Preview targets are deterministic, so activation hits the
    /// same tiles unless their scores changed in the meantime.
    private func refreshPreview() {
        guard !isConsuming, mapEffect?.phase != .pending else { return }
        if let effect = mapEffect, effect.phase == .confirmed,
           effect.type == selectedItem?.definition.type,
           !effect.isExpired(at: .now, reduceMotion: false) { return }
        guard let item = selectedItem, mapIsAtHexResolution,
              let window = mapWindowProvider() else {
            if mapEffect?.phase == .preview { mapEffect = nil }
            clearBattlePreview()
            return
        }
        let viable = viableCells(in: window, for: item.definition.type, infos: store.cachedInfos)
        let targets = selectTargets(viable, near: targetCenter(in: window), count: item.definition.squares)
        let preview = targets.isEmpty ? nil : ManeuverEffect(
            id: UUID(), type: item.definition.type, rarity: item.rarity,
            bonus: item.definition.bonus, cells: targets, phase: .preview, startedAt: .now
        )
        if mapEffect != preview { mapEffect = preview }
        if item.definition.type == .attack, let cell = targets.first {
            requestBattlePreview(item: item, cell: cell)
        } else {
            clearBattlePreview()
            if item.definition.type == .attack { battlePreviewStatus = "No viable battle tiles in view." }
        }
    }

}

extension ManeuverInventoryViewModel {
    private func requestBattlePreview(item: Item, cell: HexCell) {
        let key = BattlePreviewKey(accountID: store.session.id, itemID: item.id, cell: cell)
        guard store.session.isCurrent(key.accountID) else { return }
        let isRecent = battlePreviewDate.map { Date.now.timeIntervalSince($0) < 15 } ?? false
        if battlePreviewKey == key, battlePreviewTask != nil || isRecent { return }
        clearBattlePreview()
        battlePreviewKey = key
        battlePreviewStatus = "Calculating battle chance…"
        battlePreviewTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(250))
                guard let self, !Task.isCancelled else { return }
                let preview = try await self.service.battlePreview(cell: cell)
                guard !Task.isCancelled, self.store.session.isCurrent(key.accountID),
                      self.battlePreviewKey == key else { return }
                self.battlePreviewTask = nil
                self.battlePreviewDate = .now
                guard preview.cell == cell, preview.formulaVersion == BattleProbability.formulaVersion,
                      preview.eligible, let strength = item.definition.battleStrength,
                      BattleProbability.basisPoints(strength: strength, inputs: preview.inputs) != nil else {
                    self.battlePreviewStatus = "Battle unavailable for this tile."
                    return
                }
                self.battlePreview = preview
                self.battlePreviewStatus = nil
            } catch {
                guard let self, !Task.isCancelled, self.store.session.isCurrent(key.accountID),
                      self.battlePreviewKey == key else { return }
                self.battlePreviewTask = nil
                self.battlePreviewDate = .now
                self.battlePreviewStatus = "Couldn't load battle chance. Move the map to retry."
            }
        }
    }

    private func consumeBattle(item: Item) async {
        let accountID = store.session.id
        guard canUse, !isConsuming, selectedItemID == item.id,
              let preview = battlePreview, let chance = battleProbabilityBasisPoints,
              mapEffect?.cells == [preview.cell], store.session.isCurrent(accountID) else { return }
        let generation = analytics.generation
        func track(_ outcome: AnalyticsOutcome, failure: AnalyticsFailure? = nil) {
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            analytics.capture(.action(.maneuver, outcome, itemID: item.id, tileCount: 1,
                                      failure: failure, itemType: .attack, rarity: item.rarity), generation: generation)
        }
        isConsuming = true
        message = nil
        battlePreviewTask?.cancel()
        defer {
            isConsuming = false
            clearBattlePreview()
            if mapEffect?.phase == .pending { mapEffect = nil }
            refreshPreview()
        }
        let effect = ManeuverEffect(id: UUID(), type: .attack, rarity: item.rarity,
                                   bonus: 0, cells: [preview.cell], startedAt: .now)
        if showsMapEffects { mapEffect = effect }
        track(.attempted)
        do {
            let response = try await service.consumeManeuver(id: item.id, cells: [preview.cell],
                                                            battle: BattleDiagnostics(probabilityBasisPoints: chance))
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            guard let battle = response.battle, battle.cell == preview.cell.description else {
                throw URLError(.cannotParseResponse)
            }
            try await store.restore(response.visits)
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            reconcileInventory(response.powerups)
            presentBattle(battle.outcome, item: item, effect: effect)
            track(battle.outcome == .success ? .succeeded : .failed)
        } catch {
            guard store.session.isCurrent(accountID), !Task.isCancelled, !(error is CancellationError) else { return }
            if let failure = error as? ConsumeManeuverFailure {
                message = failure.error
                track(.failed, failure: .rejected)
            } else {
                message = "Couldn't confirm the battle result. Refresh your inventory before trying again."
                track(.failed, failure: AnalyticsFailure(error: error))
                await load()
            }
        }
    }

    private func presentBattle(_ outcome: BattleResult.Outcome, item: Item, effect: ManeuverEffect) {
        let won = outcome == .success
        message = won ? "Battle won — tile captured!"
            : "Battle lost — your maneuver was spent. Troops are unchanged."
        if showsMapEffects && mapEffect?.id == effect.id {
            mapEffect = effect.confirmed(battleOutcome: outcome)
            let accountID = store.session.id
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(ManeuverEffect.duration))
                guard let self, !Task.isCancelled, self.store.session.isCurrent(accountID),
                      self.mapEffect?.id == effect.id else { return }
                self.mapEffect = nil
                self.refreshPreview()
            }
        }
        activatedItemID = won ? item.id : nil
        activationID = UUID()
    }

    func consume(item: Item) async {
        let accountID = store.session.id
        guard store.session.isCurrent(accountID), !isConsuming,
              let item = items.first(where: { $0.id == item.id }), item.count > 0 else { return }
        if item.definition.type == .attack {
            await consumeBattle(item: item)
            return
        }
        message = nil
        guard mapIsAtHexResolution, let window = mapWindowProvider() else {
            message = "Zoom in until tiles appear to use maneuvers."
            return
        }
        let generation = analytics.generation
        var tileCount: Int?
        func track(_ outcome: AnalyticsOutcome, failure: AnalyticsFailure? = nil) {
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            analytics.capture(.action(.maneuver, outcome, itemID: item.id, tileCount: tileCount,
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
            let effect = ManeuverEffect(
                id: UUID(), type: item.definition.type, rarity: item.rarity,
                bonus: item.definition.bonus, cells: targets, startedAt: .now
            )
            if showsMapEffects { mapEffect = effect }
            let previous = try await store.applyManeuver(bonus: Double(item.definition.bonus), to: targets)
            guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
            do {
                let response = try await service.consumeManeuver(id: item.id, cells: targets)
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
                try? await store.undoManeuver(previous: previous, for: targets)
                throw error
            }
        } catch let error as ConsumeManeuverFailure {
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
