import CoreLocation
import Foundation
import OSLog
import Observation
import UIKit

@Observable
@MainActor
final class LocationService: NSObject {
    private let manager = CLLocationManager()
    private var continuation: AsyncStream<LocationSample>.Continuation?
    private var dormancyGeneration = 0
    private var lifecycleObservers: [NSObjectProtocol] = []

    private static let dormancyDelay: Duration = .seconds(60)
    private static let movementRecency: TimeInterval = 30
    /// Minimum distance from the stored fix before it is rewritten.
    private static let lastLocationRewriteDistance: CLLocationDistance = 50
    /// Maximum age of Core Location's cached fix before it is ignored.
    private static let cachedLocationMaxAge: TimeInterval = 86_400

    private(set) var samples: AsyncStream<LocationSample>
    private var trackingEnabled = false
    private var acceptingSamplesSince = Date.distantFuture
    private(set) var authorizationStatus: CLAuthorizationStatus
    private(set) var latestSample: LocationSample?
    private(set) var heading: Double?
    private var standardUpdatesActive = false
    private var hasStarted = false
    private let isDeviceCompromised: () -> Bool
    private let lastLocationStore: LastLocationStore?

    var hasLocationAccess: Bool {
        authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways
    }

    /// Best available fix before tracking produces fresh samples: the persisted
    /// last location, else Core Location's cached fix when it is recent.
    var lastKnownCoordinate: CLLocationCoordinate2D? {
        if let stored = lastLocationStore?.coordinate {
            return stored
        }
        guard let location = manager.location,
              CLLocationCoordinate2DIsValid(location.coordinate),
              abs(location.timestamp.timeIntervalSinceNow) < Self.cachedLocationMaxAge else {
            return nil
        }
        return location.coordinate
    }

    init(lastLocationStore: LastLocationStore? = nil,
         isDeviceCompromised: @escaping () -> Bool = { false }) {
        self.isDeviceCompromised = isDeviceCompromised
        self.lastLocationStore = lastLocationStore
        var continuation: AsyncStream<LocationSample>.Continuation!
        self.samples = AsyncStream(bufferingPolicy: .bufferingNewest(16)) { continuation = $0 }
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        self.continuation = continuation
        manager.delegate = self
    }

    func requestAuthorization() {
        manager.requestAlwaysAuthorization()
    }

    func enableTracking(acceptingSamplesSince date: Date = .now) {
        guard !trackingEnabled, !isDeviceCompromised() else { return }
        acceptingSamplesSince = date
        let stream = AsyncStream<LocationSample>.makeStream(bufferingPolicy: .bufferingNewest(16))
        samples = stream.stream
        continuation = stream.continuation
        trackingEnabled = true
        start()
    }

    func stop() {
        trackingEnabled = false
        acceptingSamplesSince = .distantFuture
        hasStarted = false
        dormancyGeneration += 1
        manager.stopUpdatingLocation()
        manager.stopMonitoringSignificantLocationChanges()
        manager.stopUpdatingHeading()
        for region in manager.monitoredRegions where region.identifier == WalkingGeofence.identifier {
            manager.stopMonitoring(for: region)
        }
        lifecycleObservers.forEach { NotificationCenter.default.removeObserver($0) }
        lifecycleObservers.removeAll()
        standardUpdatesActive = false
        latestSample = nil
        heading = nil
        continuation?.finish()
        continuation = nil
    }

    func start() {
        guard trackingEnabled, hasLocationAccess, !hasStarted, !isDeviceCompromised() else { return }
        hasStarted = true
        manager.startMonitoringSignificantLocationChanges()
        manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        manager.distanceFilter = 20
        manager.pausesLocationUpdatesAutomatically = true
        manager.activityType = .fitness
        lifecycleObservers = [
            NotificationCenter.default.addObserver(
                forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.appBecameActive() }
            },
            NotificationCenter.default.addObserver(
                forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.appEnteredBackground() }
            },
        ]
        if UIApplication.shared.applicationState == .active {
            appBecameActive()
        }
    }

    private func recordLastLocation(_ sample: LocationSample) {
        guard let store = lastLocationStore else { return }
        if let existing = store.coordinate {
            let previous = CLLocation(latitude: existing.latitude, longitude: existing.longitude)
            let current = CLLocation(latitude: sample.latitude, longitude: sample.longitude)
            guard previous.distance(from: current) >= Self.lastLocationRewriteDistance else { return }
        }
        store.save(sample.coordinate)
    }

    private func refreshGeofence(using location: CLLocation) {
        guard manager.authorizationStatus == .authorizedAlways,
              CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self),
              let region = WalkingGeofence.region(
                  for: location,
                  replacing: manager.monitoredRegions.first { $0.identifier == WalkingGeofence.identifier },
                  maximumRadius: manager.maximumRegionMonitoringDistance
              ) else { return }
        manager.startMonitoring(for: region)
    }

    private func resumeTrackingFromGeofence(for region: CLRegion) {
        guard trackingEnabled, region.identifier == WalkingGeofence.identifier else { return }
        if standardUpdatesActive {
            manager.requestLocation()
        } else {
            manager.startUpdatingLocation()
            standardUpdatesActive = true
            scheduleDormancyCheck()
        }
    }

    private func scheduleDormancyCheck() {
        dormancyGeneration += 1
        let generation = dormancyGeneration
        Task { [weak self] in
            try? await Task.sleep(for: Self.dormancyDelay)
            guard let self, generation == self.dormancyGeneration else { return }
            self.considerGoingDormant()
        }
    }

    private func considerGoingDormant() {
        guard standardUpdatesActive,
              UIApplication.shared.applicationState != .active else { return }
        if let timestamp = latestSample?.timestamp,
           Date().timeIntervalSince(timestamp) < Self.movementRecency {
            scheduleDormancyCheck()
        } else {
            goDormant()
        }
    }

    private func goDormant() {
        manager.stopUpdatingLocation()
        standardUpdatesActive = false
    }

    @objc private func appBecameActive() {
        guard trackingEnabled, hasLocationAccess else { return }
        dormancyGeneration += 1
        manager.startUpdatingLocation()
        standardUpdatesActive = true
        if CLLocationManager.headingAvailable() {
            manager.headingFilter = 5
            manager.startUpdatingHeading()
        }
    }

    @objc private func appEnteredBackground() {
        manager.stopUpdatingHeading()
        scheduleDormancyCheck()
    }
}

extension LocationService: CLLocationManagerDelegate {
    nonisolated func locationManager(
        _ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]
    ) {
        MainActor.assumeIsolated {
            guard trackingEnabled, hasStarted else { return }
            let locationType: LocationType = UIApplication.shared.applicationState == .active
                ? .foreground : .background
            let locations = locations.filter { $0.timestamp >= acceptingSamplesSince }
            for location in locations {
                let sample = LocationSample(location: location, locationType: locationType)
                latestSample = sample
                recordLastLocation(sample)
                continuation?.yield(sample)
            }
            if let location = locations.max(by: { $0.timestamp < $1.timestamp }) {
                refreshGeofence(using: location)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        MainActor.assumeIsolated {
            resumeTrackingFromGeofence(for: region)
        }
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion
    ) {
        guard state == .outside else { return }
        MainActor.assumeIsolated {
            resumeTrackingFromGeofence(for: region)
        }
    }

    nonisolated func locationManagerDidPauseLocationUpdates(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            if UIApplication.shared.applicationState != .active {
                goDormant()
            }
        }
    }

    nonisolated func locationManager(
        _ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error
    ) {
        Logger().error("Geofence monitoring failed: \(error)")
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            authorizationStatus = status
            if hasLocationAccess {
                start()
            }
            if trackingEnabled, status == .authorizedAlways {
                manager.requestLocation()
                for region in manager.monitoredRegions where region.identifier == WalkingGeofence.identifier {
                    manager.requestState(for: region)
                }
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let heading: Double? = if newHeading.trueHeading >= 0 {
            newHeading.trueHeading
        } else if newHeading.magneticHeading >= 0 {
            newHeading.magneticHeading
        } else {
            nil
        }
        MainActor.assumeIsolated {
            guard trackingEnabled, hasStarted, newHeading.timestamp >= acceptingSamplesSince else { return }
            self.heading = heading
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Logger().error("Location update failed: \(error)")
    }
}

enum WalkingGeofence {
    static let identifier = "walking-location"
    static let radius: CLLocationDistance = 50

    static func region(
        for location: CLLocation,
        replacing existing: CLRegion?,
        maximumRadius: CLLocationDistance,
        now: Date = Date()
    ) -> CLCircularRegion? {
        guard maximumRadius > 0,
              CLLocationCoordinate2DIsValid(location.coordinate),
              (0 ... VisitScorePolicy.maxHorizontalAccuracy).contains(location.horizontalAccuracy),
              abs(location.timestamp.timeIntervalSince(now)) <= 60 else { return nil }
        let effectiveRadius = min(radius, maximumRadius)
        if let existing = existing as? CLCircularRegion {
            let center = CLLocation(latitude: existing.center.latitude, longitude: existing.center.longitude)
            guard location.distance(from: center) >= effectiveRadius / 2 else { return nil }
        }
        let region = CLCircularRegion(center: location.coordinate, radius: effectiveRadius, identifier: identifier)
        region.notifyOnEntry = false
        region.notifyOnExit = true
        return region
    }
}
