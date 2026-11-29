import ASKCore
import Foundation

/// Result of a social idToken sign-in: the session token plus whether the
/// account was just created (used to decide if banner setup is needed).
struct SocialAuthResult {
    let token: String
    let isNewUser: Bool
}

/// POSTs a native provider idToken to better-auth's `sign-in/social` endpoint.
/// better-auth verifies the token and responds with `{ token, user }` plus the
/// `set-auth-token` header via the bearer plugin.
struct SocialSignInRequest: HTTPRequest {
    typealias ResponseType = SocialAuthResult

    struct IDToken: Encodable {
        let token: String
        let accessToken: String?
        let nonce: String?
        let user: SocialSignInCredentials.User?
    }

    struct Body: Encodable {
        let provider: String
        let idToken: IDToken
    }

    let endpoint = "api/auth/sign-in/social"
    let method = "POST"
    let body: Data?
    let headers: [String: String]
    let params: [String: String] = [:]

    init(
        provider: String, idToken: String, accessToken: String?, origin: String?,
        nonce: String? = nil, user: SocialSignInCredentials.User? = nil
    ) {
        self.body = try? JSONEncoder().encode(Body(
            provider: provider,
            idToken: IDToken(token: idToken, accessToken: accessToken, nonce: nonce, user: user)
        ))
        var headers = ["Content-Type": "application/json"]
        if let origin {
            headers["Origin"] = origin
        }
        self.headers = headers
    }

    func decode(data: Data, response: URLResponse) throws -> SocialAuthResult {
        if let httpResponse = response as? HTTPURLResponse,
           let token = httpResponse.value(forHTTPHeaderField: "set-auth-token") {
            return SocialAuthResult(token: token, isNewUser: Self.isNewUser(data: data))
        }

        if let decoded = try? JSONDecoder().decode(SocialTokenResponse.self, from: data),
           let token = decoded.token {
            return SocialAuthResult(token: token, isNewUser: decoded.isNewUser())
        }

        throw AuthError.missingToken
    }

    /// Treats accounts created within the last 60 seconds as new.
    private static func isNewUser(data: Data) -> Bool {
        (try? JSONDecoder().decode(SocialTokenResponse.self, from: data))?.isNewUser() ?? false
    }
}

private nonisolated struct SocialTokenResponse: Decodable {
    let token: String?
    let user: User?

    struct User: Decodable {
        let createdAt: String?
    }

    func isNewUser(now: Date = Date(), threshold: TimeInterval = 60) -> Bool {
        guard let createdAt = user?.createdAt else { return false }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = formatter.date(from: createdAt)
        if date == nil {
            formatter.formatOptions = [.withInternetDateTime]
            date = formatter.date(from: createdAt)
        }
        guard let date else { return false }
        return now.timeIntervalSince(date) < threshold
    }
}
