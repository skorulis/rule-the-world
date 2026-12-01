import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct DeviceTokenRequestTests {
    private func service(
        status: Int = 200,
        body: String,
        token: String? = "session-token",
        verify: @escaping (URLRequest) -> Void
    ) -> AuthenticatedService {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        if let token { tokens.save(token) }
        return AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            verify(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        })
    }

    private func decodedBody(_ request: URLRequest) throws -> [String: Any] {
        try #require(request.httpBody)
        let body = try JSONSerialization.jsonObject(with: request.httpBody!) as? [String: Any]
        return try #require(body)
    }

    @Test func registersTokenWithEnvironment() async throws {
        var captured: URLRequest?
        let service = service(body: #"{"registered":true}"#) { captured = $0 }
        try await service.registerDeviceToken(token: "abc123", environment: "development")
        let request = try #require(captured)
        #expect(request.url?.path == "/api/device-tokens")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer session-token")
        let body = try decodedBody(request)
        #expect(body["token"] as? String == "abc123")
        #expect(body["environment"] as? String == "development")
        #expect(body["enabled"] == nil)
    }

    @Test func explicitEnabledFlagIsEncoded() async throws {
        var captured: URLRequest?
        let service = service(body: #"{"registered":true}"#) { captured = $0 }
        try await service.registerDeviceToken(token: "abc123", environment: "development", enabled: false)
        let body = try decodedBody(try #require(captured))
        #expect(body["enabled"] as? Bool == false)
    }

    @Test func unregistersUsingExplicitAuthTokenWithoutStoredToken() async throws {
        var captured: URLRequest?
        let service = service(body: #"{"deleted":true}"#, token: nil) { captured = $0 }
        try await service.unregisterDeviceToken(token: "abc123", authToken: "logout-token")
        let request = try #require(captured)
        #expect(request.httpMethod == "DELETE")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer logout-token")
        #expect(try decodedBody(request)["token"] as? String == "abc123")
    }

    @Test func storedTokenStillAppliedToRegularRequests() async throws {
        var captured: URLRequest?
        let service = service(body: #"{"registered":true}"#) { captured = $0 }
        try await service.registerDeviceToken(token: "abc123", environment: "production")
        #expect(try #require(captured).value(forHTTPHeaderField: "Authorization") == "Bearer session-token")
    }
}
