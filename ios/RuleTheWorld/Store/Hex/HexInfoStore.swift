import Foundation
import GRDB
import OSLog
import Observation

@Observable
@MainActor
final class HexInfoStore {
    private(set) var snapshot = HexOwnershipSnapshot(states: [:])
    private(set) var cachedInfos: [HexCell: HexInfo] = [:]

    private let database: AppDatabase
    var session: AccountSession { database.session }

    func clearCache() {
        cachedInfos = [:]
        snapshot = HexOwnershipSnapshot(states: [:])
    }

    init(database: AppDatabase) {
        self.database = database
        Task {
            await reload()
        }
    }

    func recordVisit(_ cell: HexCell, score: Double = 1, at date: Date = .now) async throws -> HexVisit {
        let visit = try await database.write { db in
            var info = try HexInfo.fetchOne(db, key: cell)
                ?? HexInfo(cell: cell, totals: nil, userVisit: nil)
            let previous = info.userVisit ?? HexVisit(lastVisit: .distantPast, score: 0, lastScore: 0)
            let visit = previous.recordingVisit(score: score, at: date)
            info.userVisit = visit
            if visit.total > previous.total {
                info.totals?.totalVisits += 1
            }
            try info.save(db)
            return visit
        }
        await reload()
        return visit
    }

    func restore(_ infos: [HexInfo]) async throws {
        try await database.write { db in
            for remote in infos {
                let local = try HexInfo.fetchOne(db, key: remote.cell)
                try self.merged(remote: remote, local: local).save(db)
            }
        }
        await reload()
    }

    func save(_ info: HexInfo) async throws -> HexInfo {
        let merged = try await database.write { db in
            let merged = self.merged(remote: info, local: try HexInfo.fetchOne(db, key: info.cell))
            try merged.save(db)
            return merged
        }
        await reload()
        return merged
    }

    func info(for cell: HexCell) async throws -> HexInfo? {
        try await database.read { db in
            try HexInfo.fetchOne(db, key: cell)
        }
    }

    func infos(for cells: [HexCell]) async throws -> [HexInfo] {
        try await database.read { db in
            try HexInfo.fetchAll(db, keys: cells)
        }
    }

    /// Optimistically adds `bonus` to the user's score on each cell so the map
    /// updates instantly. Returns the previous infos so callers can roll back
    /// if the server rejects the consume.
    @discardableResult
    func applyManeuver(bonus: Double, to cells: [HexCell]) async throws -> [HexInfo] {
        let previous = try await database.write { db in
            let previous = try HexInfo.fetchAll(db, keys: cells)
            for cell in cells {
                var info = try HexInfo.fetchOne(db, key: cell)
                    ?? HexInfo(cell: cell, totals: nil, userVisit: nil)
                var visit = info.userVisit ?? HexVisit(lastVisit: .distantPast, score: 0, lastScore: 0)
                visit.score += bonus
                info.userVisit = visit
                try info.save(db)
            }
            return previous
        }
        await reload()
        return previous
    }

    /// Undoes an optimistic `applyManeuver`: writes the previous records back
    /// verbatim (no max-merge) and deletes records created for cells that had
    /// none before.
    func undoManeuver(previous: [HexInfo], for cells: [HexCell]) async throws {
        try await database.write { db in
            let restored = Set(previous.map(\.cell))
            for var info in previous {
                let current = try HexInfo.fetchOne(db, key: info.cell)?.userVisit
                if var visit = info.userVisit, let current {
                    let penalty = max(visit.battlePenalty, current.battlePenalty)
                    visit.score = max(0, visit.score + visit.battlePenalty - penalty)
                    visit.battlePenalty = penalty
                    info.userVisit = visit
                } else if let current, current.battlePenalty > 0 {
                    info.userVisit = current
                }
                try info.save(db)
            }
            for cell in cells where !restored.contains(cell) {
                let penalty = try HexInfo.fetchOne(db, key: cell)?.userVisit?.battlePenalty ?? 0
                if penalty == 0 { try HexInfo.deleteOne(db, key: cell) }
            }
        }
        await reload()
    }

    func staleCells(in cells: [HexCell], asOf date: Date = .now) async throws -> [HexCell] {
        let threshold = date.addingTimeInterval(-HexInfoRefreshPolicy.staleInterval)
        return try await database.read { db in
            let updates = Dictionary(
                uniqueKeysWithValues: try HexInfo.fetchAll(db, keys: cells).map {
                    ($0.cell, $0.lastUpdate ?? .distantPast)
                }
            )
            return cells.enumerated()
                .filter { (updates[$0.element] ?? .distantPast) < threshold }
                .sorted {
                    let left = updates[$0.element] ?? .distantPast
                    let right = updates[$1.element] ?? .distantPast
                    return left == right ? $0.offset < $1.offset : left < right
                }
                .map(\.element)
        }
    }

    func visit(for cell: HexCell) async throws -> HexVisit? {
        try await info(for: cell)?.userVisit
    }

    func reload() async {
        let id = session.id
        do {
            let infos = try await database.read { db in
                try HexInfo.fetchAll(db)
            }
            guard session.isCurrent(id) else { return }
            cachedInfos = Dictionary(infos.map { ($0.cell, $0) }, uniquingKeysWith: { first, _ in first })
            snapshot = HexOwnershipSnapshot(infos: infos)
        } catch is CancellationError {
            return
        } catch {
            Logger().error("HexInfoStore reload failed: \(error)")
        }
    }

    private nonisolated func merged(remote: HexInfo, local: HexInfo?) -> HexInfo {
        var merged = remote
        guard let local else { return merged }
        merged.totals = remote.totals ?? local.totals
        merged.regions = remote.regions ?? local.regions
        merged.lastUpdate = remote.lastUpdate ?? local.lastUpdate
        switch (remote.userVisit, local.userVisit) {
        case (nil, let localVisit?):
            merged.userVisit = localVisit
        case (var remoteVisit?, let localVisit?):
            remoteVisit.total = max(localVisit.total, remoteVisit.total)
            let penalty = max(localVisit.battlePenalty, remoteVisit.battlePenalty)
            remoteVisit.score = max(localVisit.score + localVisit.battlePenalty,
                                    remoteVisit.score + remoteVisit.battlePenalty) - penalty
            remoteVisit.battlePenalty = penalty
            if HexVisit.scoringCalendar.isDate(localVisit.lastVisit, inSameDayAs: remoteVisit.lastVisit) {
                remoteVisit.lastScore = max(localVisit.lastScore, remoteVisit.lastScore)
            } else if localVisit.lastVisit > remoteVisit.lastVisit {
                remoteVisit.lastScore = localVisit.lastScore
            }
            remoteVisit.lastVisit = max(localVisit.lastVisit, remoteVisit.lastVisit)
            merged.userVisit = remoteVisit
        default:
            break
        }
        return merged
    }
}
