import Foundation
import Observation
import OSLog

@Observable
@MainActor
final class HexCellDetailViewModel {
    let cell: HexCell
    private(set) var info: HexInfo?
    private(set) var isLoadingTotals = false
    @ObservationIgnored private(set) var initialLoadTask: Task<Void, Never>?

    var visit: HexVisit? { info?.userVisit }
    var visitCount: Int { info?.userVisit?.total ?? 0 }
    var countryName: String? { info?.regions?.country.flatMap { regionNames.name(for: $0) } }
    var stateName: String? { info?.regions?.state.flatMap { regionNames.name(for: $0) } }
    var suburbName: String? { info?.regions?.suburb.flatMap { regionNames.name(for: $0) } }
    var locationName: String? {
        let parts = [suburbName, stateName, countryName].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    private let store: HexInfoStore
    private let totalsProvider: (any HexTotalsProviding)?
    private let regionNames: RegionNameCatalog

    init(
        cell: HexCell, store: HexInfoStore, logStore: HexVisitLogStore,
        totalsProvider: (any HexTotalsProviding)? = nil,
        regionNames: RegionNameCatalog = RegionNameCatalog()
    ) {
        self.cell = cell
        self.store = store
        self.totalsProvider = totalsProvider
        self.regionNames = regionNames
        initialLoadTask = Task {
            await load()
        }
    }

    func load() async {
        let accountID = store.session.id
        guard store.session.isCurrent(accountID) else { return }
        do {
            let cached = try await store.info(for: cell)
            guard store.session.isCurrent(accountID) else { return }
            info = cached
        } catch {
            Logger().error("Hex cell lookup failed: \(error)")
        }
        guard store.session.isCurrent(accountID), let totalsProvider else { return }
        isLoadingTotals = true
        defer { isLoadingTotals = false }
        do {
            for remote in try await totalsProvider.totals(for: [cell]) where remote.cell == cell {
                guard store.session.isCurrent(accountID), !Task.isCancelled else { return }
                let saved = try await store.save(remote)
                guard store.session.isCurrent(accountID) else { return }
                info = saved
            }
        } catch {
            Logger().error("Hex totals lookup failed: \(error)")
        }
    }
}
