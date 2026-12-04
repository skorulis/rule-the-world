import ASKCore
import CoreLocation
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct LastLocationStoreTests {
    @Test func emptyStoreHasNoCoordinate() {
        let store = LastLocationStore(keyValueStore: InMemoryKeyValueStore())
        #expect(store.coordinate == nil)
    }

    @Test func savedCoordinatePersistsAcrossInstances() {
        let values = InMemoryKeyValueStore()
        LastLocationStore(keyValueStore: values).save(
            CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12)
        )
        let coordinate = LastLocationStore(keyValueStore: values).coordinate
        #expect(coordinate?.latitude == 51.5)
        #expect(coordinate?.longitude == -0.12)
    }

    @Test func invalidCoordinateIsRejected() {
        let values = InMemoryKeyValueStore()
        let store = LastLocationStore(keyValueStore: values)
        store.save(CLLocationCoordinate2D(latitude: 120, longitude: 0))
        store.save(CLLocationCoordinate2D(latitude: .nan, longitude: 0))
        #expect(store.coordinate == nil)
    }

    @Test func corruptRecordReadsAsEmpty() {
        let values = InMemoryKeyValueStore()
        values.set(Data("not json".utf8), forKey: LastLocationStore.key)
        #expect(LastLocationStore(keyValueStore: values).coordinate == nil)
    }
}
