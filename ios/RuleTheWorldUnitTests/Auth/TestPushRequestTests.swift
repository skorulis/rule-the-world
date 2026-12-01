import ASKCore
import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct TestPushRequestTests {
    private func service(
        status: Int = 200,
        body: String,
        verify: @escaping (URLRequest) -> Void
    ) -> AuthenticatedService {
        let tokens = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        tokens.save("session-token")
        return AuthenticatedService(tokenStore: tokens, urlSession: FakeURLSession { request in
            verify(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        })
    }

    @Test func postsToDebugEndpointWithAuth() async throws {
        var captured: URLRequest?
        let service = service(body: #"{"tokens":1,"sent":1,"failed":0,"reasons":[]}"#) { captured = $0 }
        let response = try await service.sendTestPush()
        #expect(response.sent == 1)
        let request = try #require(captured)
        #expect(request.url?.path == "/api/debug/test_push")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer session-token")
    }

    @Test func surfacesServerErrorMessageAndReasons() async throws {
        let service = service(
            status: 502,
            body: #"{"tokens":1,"sent":0,"failed":1,"reasons":["BadDeviceToken"]}"#
        ) { _ in }
        do {
            _ = try await service.sendTestPush()
            Issue.record("Expected failure")
        } catch {
            #expect(error.localizedDescription.contains("BadDeviceToken"))
        }
    }
}
