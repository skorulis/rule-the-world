import Foundation
import Testing
@testable import RuleTheWorld

struct EndpointServiceTests {
    private let defaults: UserDefaults
    private let settings: EndpointService

    init() {
        defaults = UserDefaults(suiteName: "EndpointServiceTests.\(UUID().uuidString)")!
        settings = EndpointService(defaults: defaults)
    }

    @Test func defaultsToPlatformEndpoint() {
        #expect(settings.endpoint == EndpointService.defaultEndpoint)
    }

    @Test func persistsEndpoint() {
        settings.endpoint = .mock
        #expect(EndpointService(defaults: defaults).endpoint == .mock)
    }

    @Test func persistsProductionEndpoint() {
        settings.endpoint = .production
        #expect(EndpointService(defaults: defaults).endpoint == .production)
    }

    @Test func productionIsAvailableInPicker() {
        #expect(NetworkEndpoint.allCases.contains(.production))
        #expect(NetworkEndpoint.production.title == "Production (rule-the-world.vercel.app)")
    }

    @Test func endpointBaseURLs() {
        #expect(NetworkEndpoint.local.baseURL == "http://localhost:3001")
        #expect(NetworkEndpoint.mock.baseURL == "http://localhost:3001")
        #expect(NetworkEndpoint.production.baseURL == "https://rule-the-world.vercel.app")
    }

    @Test func productionUsesRealSession() {
        #expect(NetworkEndpoint.production.makeSession() is URLSession)
    }

    @Test func fallsBackToDefaultForInvalidValue() {
        defaults.set("bogus", forKey: EndpointService.endpointKey)
        #expect(settings.endpoint == EndpointService.defaultEndpoint)
    }
}
