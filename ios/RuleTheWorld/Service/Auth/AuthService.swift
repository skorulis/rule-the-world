import ASKCore
import Foundation

enum AuthError: LocalizedError {
    case invalidCredentials
    case invalidSocialCredentials
    case missingToken
    case transport(Error)

    var errorDescription: String? {
        switch self {
        case .invalidCredentials:
            "Invalid email or password."
        case .invalidSocialCredentials:
            "Could not verify your sign-in. Try again."
        case .missingToken:
            "The server did not return a session token."
        case .transport:
            "Could not reach the server. Check your connection and try again."
        }
    }
}

final class AuthService: HTTPService {
    private let baseURL: String?

    init(
        baseURL: String? = "http://localhost:3001",
        urlSession: URLSessionProtocol = URLSession(configuration: .default)
    ) {
        self.baseURL = baseURL
        super.init(baseURL: baseURL, logger: .init(level: .errors), urlSession: urlSession)
    }

    func signIn(email: String, password: String) async throws -> String {
        try await authenticate(endpoint: "api/auth/sign-in/email", body: [
            "email": email,
            "password": password,
        ])
    }

    func signUp(name: String, email: String, password: String) async throws -> String {
        try await authenticate(endpoint: "api/auth/sign-up/email", body: [
            "name": name,
            "email": email,
            "password": password,
        ])
    }

    func signInWithGoogle(idToken: String, accessToken: String?) async throws -> SocialAuthResult {
        try await signInSocial(provider: "google", credentials: .init(idToken: idToken, accessToken: accessToken))
    }

    func signInWithApple(credentials: SocialSignInCredentials) async throws -> SocialAuthResult {
        try await signInSocial(provider: "apple", credentials: credentials)
    }

    private func signInSocial(provider: String, credentials: SocialSignInCredentials) async throws -> SocialAuthResult {
        do {
            return try await execute(request: SocialSignInRequest(
                provider: provider, idToken: credentials.idToken, accessToken: credentials.accessToken,
                origin: baseURL, nonce: credentials.nonce, user: credentials.user
            ))
        } catch let error as URLError {
            if error.code == .badServerResponse {
                throw AuthError.invalidSocialCredentials
            }
            throw AuthError.transport(error)
        }
    }

    private func authenticate(endpoint: String, body: [String: String]) async throws -> String {
        do {
            return try await execute(request: TokenRequest(endpoint: endpoint, body: body, origin: baseURL))
        } catch let error as URLError {
            if error.code == .badServerResponse {
                throw AuthError.invalidCredentials
            }
            throw AuthError.transport(error)
        }
    }
}
