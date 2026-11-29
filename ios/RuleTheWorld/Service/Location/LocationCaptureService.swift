import CoreLocation
import Foundation
import OSLog

@MainActor
final class LocationCaptureService {
    private let grid: HexGridService
    let store: HexInfoStore
    let logStore: HexVisitLogStore
    private let haptics: any CaptureHaptics
    private let onNewDailyHex: @MainActor () -> Void
    private let onBackgroundVisit: @MainActor () -> Void
    private var task: Task<Void, Never>?

    struct Recorded: Equatable {
        let cell: HexCell
        let score: Double
        let date: Date
    }

    private(set) var lastRecorded: Recorded?

    init(
        grid: HexGridService,
        store: HexInfoStore,
        logStore: HexVisitLogStore,
        haptics: (any CaptureHaptics)? = nil,
        onNewDailyHex: @escaping @MainActor () -> Void = {},
        onBackgroundVisit: @escaping @MainActor () -> Void = {}
    ) {
        self.grid = grid
        self.store = store
        self.logStore = logStore
        self.haptics = haptics ?? UICaptureHaptics()
        self.onNewDailyHex = onNewDailyHex
        self.onBackgroundVisit = onBackgroundVisit
    }

    func stop() {
        task?.cancel()
        task = nil
        lastRecorded = nil
    }

    func start(samples: AsyncStream<LocationSample>) {
        stop()
        let id = store.session.id
        task = Task {
            for await sample in samples {
                guard !Task.isCancelled, store.session.isCurrent(id) else { return }
                await handle(sample)
            }
        }
    }

    func addRandomNearbyVisits(near coordinate: CLLocationCoordinate2D, now: Date = .now) async throws {
        let id = store.session.id
        guard store.session.isActive, store.session.isCurrent(id) else { throw CancellationError() }
        guard CLLocationCoordinate2DIsValid(coordinate) else {
            throw NearbyVisitError.invalidLocation
        }
        let latitude = coordinate.latitude * .pi / 180
        let longitude = coordinate.longitude * .pi / 180
        var samples: [(HexCell, LocationSample)] = []
        var cells = Set<HexCell>()
        if let latest = try await logStore.latest() {
            cells.insert(latest.cell)
        }
        for _ in 0..<100 {
            let bearing = Double.random(in: 0..<(2 * .pi))
            let distance = sqrt(Double.random(in: 0...1)) * 500 / 6_371_000
            let nearbyLatitude = asin(sin(latitude) * cos(distance) + cos(latitude) * sin(distance) * cos(bearing))
            let nearbyLongitude = longitude + atan2(
                sin(bearing) * sin(distance) * cos(latitude),
                cos(distance) - sin(latitude) * sin(nearbyLatitude)
            )
            let sample = LocationSample(
                latitude: nearbyLatitude * 180 / .pi,
                longitude: (nearbyLongitude * 180 / .pi + 540).truncatingRemainder(dividingBy: 360) - 180,
                speed: 1,
                course: nil,
                horizontalAccuracy: 10,
                timestamp: now.addingTimeInterval(Double(samples.count - 5) * 60)
            )
            let cell = grid.cell(containing: sample.coordinate, resolution: HexGridService.baseResolution)
            guard cell.rawValue != 0, cells.insert(cell).inserted else { continue }
            samples.append((cell, sample))
            if samples.count == 5 { break }
        }
        guard samples.count == 5 else { throw NearbyVisitError.notEnoughCells }
        for (cell, sample) in samples {
            guard !Task.isCancelled, store.session.isCurrent(id) else { throw CancellationError() }
            _ = try await store.recordVisit(cell, at: sample.timestamp)
            guard !Task.isCancelled, store.session.isCurrent(id) else { throw CancellationError() }
            let result = try await logStore.recordWithResult(HexVisitLog(sample: sample, cell: cell, score: 1))
            guard !Task.isCancelled, store.session.isCurrent(id) else { throw CancellationError() }
            if result.isNewDailyVisit { onNewDailyHex() }
        }
    }

    private enum NearbyVisitError: LocalizedError {
        case invalidLocation
        case notEnoughCells

        var errorDescription: String? {
            switch self {
            case .invalidLocation: "The current location is invalid."
            case .notEnoughCells: "Could not find five nearby hexagons. Please try again."
            }
        }
    }

    func handle(_ sample: LocationSample) async {
        let id = store.session.id
        guard !Task.isCancelled, store.session.isActive,
              store.session.isCurrent(id), VisitScorePolicy.isAcceptable(sample) else { return }
        let cell = grid.cell(
            containing: sample.coordinate,
            resolution: HexGridService.baseResolution
        )
        let score = VisitScorePolicy.score(forSpeed: sample.speed)
        if let last = lastRecorded,
           last.cell == cell,
           score <= last.score,
           HexVisit.scoringCalendar.isDate(last.date, inSameDayAs: sample.timestamp) {
            return
        }
        do {
            let wasOwned = store.snapshot.states[cell]?.isOwned ?? false
            _ = try await store.recordVisit(cell, score: score, at: sample.timestamp)
            guard !Task.isCancelled, store.session.isCurrent(id) else { return }
            let result = try await logStore.recordWithResult(HexVisitLog(sample: sample, cell: cell, score: score))
            guard !Task.isCancelled, store.session.isCurrent(id) else { return }
            lastRecorded = Recorded(cell: cell, score: score, date: sample.timestamp)
            if result.isNewDailyVisit, sample.locationType == .foreground {
                onNewDailyHex()
            }
            if sample.locationType == .background {
                onBackgroundVisit()
            }
            if !wasOwned, store.snapshot.states[cell]?.isOwned == true {
                haptics.captureFeedback()
            } else {
                haptics.visitFeedback()
            }
        } catch is CancellationError {
            return
        } catch {
            Logger().error("recordVisit failed: \(error)")
        }
    }
}
