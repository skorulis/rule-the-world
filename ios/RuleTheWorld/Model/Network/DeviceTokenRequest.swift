import ASKCore
import Foundation

struct RegisterDeviceTokenRequest: HTTPRequest {
    typealias ResponseType = RegisterDeviceTokenResponse

    let endpoint = "api/device-tokens"
    let method = "POST"
    let params: [String: String] = [:]
    let headers = ["Content-Type": "application/json"]
    let body: Data?

    /// `enabled` is optional so routine re-registrations don't clobber a stored opt-out.
    init(token: String, environment: String, enabled: Bool? = nil) throws {
        body = try JSONEncoder().encode(Body(token: token, environment: environment, enabled: enabled))
    }

    private struct Body: Encodable {
        let token: String
        let environment: String
        let enabled: Bool?
    }

    func decode(data: Data, response: URLResponse) throws -> RegisterDeviceTokenResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(RegisterDeviceTokenResponse.self, from: data)
    }
}

nonisolated struct RegisterDeviceTokenResponse: Decodable, Sendable {
    let registered: Bool
}

struct UnregisterDeviceTokenRequest: HTTPRequest {
    typealias ResponseType = UnregisterDeviceTokenResponse

    let endpoint = "api/device-tokens"
    let method = "DELETE"
    let params: [String: String] = [:]
    let headers: [String: String]
    let body: Data?

    /// `authToken` is passed explicitly because logout clears `AuthTokenStore` before
    /// this request runs.
    init(token: String, authToken: String) throws {
        var headers = ["Content-Type": "application/json"]
        headers["Authorization"] = "Bearer \(authToken)"
        self.headers = headers
        body = try JSONEncoder().encode(["token": token])
    }

    func decode(data: Data, response: URLResponse) throws -> UnregisterDeviceTokenResponse {
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(UnregisterDeviceTokenResponse.self, from: data)
    }
}

nonisolated struct UnregisterDeviceTokenResponse: Decodable, Sendable {
    let deleted: Bool
}
