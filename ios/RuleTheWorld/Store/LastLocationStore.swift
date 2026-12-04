import ASKCore
import CoreLocation
import Foundation

/// Device-level record of the player's last accepted location fix so the map can
/// open on their neighbourhood instead of a hardcoded city. Device-scoped by
/// design (not account data): it survives account boundaries on the same device
/// and is cleared only by uninstalling.
final class LastLocationStore {
    static let key = "last-location"

    private let keyValueStore: PKeyValueStore

    init(keyValueStore: PKeyValueStore) {
        self.keyValueStore = keyValueStore
    }

    private struct Record: Codable {
        let latitude: Double
        let longitude: Double
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let record: Record = try? keyValueStore.codable(forKey: Self.key) else { return nil }
        let coordinate = CLLocationCoordinate2D(
            latitude: record.latitude, longitude: record.longitude
        )
        return CLLocationCoordinate2DIsValid(coordinate) ? coordinate : nil
    }

    func save(_ coordinate: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(coordinate) else { return }
        try? keyValueStore.set(
            codable: Record(latitude: coordinate.latitude, longitude: coordinate.longitude),
            forKey: Self.key
        )
    }
}
