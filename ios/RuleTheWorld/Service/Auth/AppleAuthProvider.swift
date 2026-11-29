import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

@MainActor
protocol AppleAuthProviding: SocialAuthProviding {}

@MainActor
final class AppleAuthProvider: NSObject, AppleAuthProviding,
    ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var controller: ASAuthorizationController?
    private var continuation: CheckedContinuation<SocialSignInCredentials, Error>?
    private var anchor: UIWindow?
    private var nonce: String?
    private var attemptID: UUID?

    func signIn(presenting: UIViewController) async throws -> SocialSignInCredentials {
        try Task.checkCancellation()
        guard continuation == nil else { throw CancellationError() }
        guard let window = presenting.viewIfLoaded?.window else { throw URLError(.cannotFindHost) }
        let nonce = try Self.makeNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        let attempt = ASAuthorizationController(authorizationRequests: [request])
        attempt.delegate = self
        attempt.presentationContextProvider = self
        self.nonce = nonce
        anchor = window
        controller = attempt
        let id = UUID()
        attemptID = id
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                if Task.isCancelled {
                    finish(.failure(CancellationError()))
                } else {
                    attempt.performRequests()
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard self?.attemptID == id else { return }
                self?.signOut()
            }
        }
    }

    func signOut() {
        controller?.cancel()
        finish(.failure(CancellationError()))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        anchor ?? ASPresentationAnchor()
    }

    func authorizationController(
        controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        guard self.controller === controller else { return }
        do {
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let nonce else { throw URLError(.cannotParseResponse) }
            finish(.success(try Self.credentials(
                identityToken: credential.identityToken, fullName: credential.fullName, nonce: nonce
            )))
        } catch {
            finish(.failure(error))
        }
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        guard self.controller === controller else { return }
        if let error = error as? ASAuthorizationError, error.code == .canceled {
            finish(.failure(SocialAuthError.cancelled))
        } else {
            finish(.failure(error))
        }
    }

    static func credentials(
        identityToken: Data?, fullName: PersonNameComponents?, nonce: String
    ) throws -> SocialSignInCredentials {
        guard let identityToken, let token = String(data: identityToken, encoding: .utf8),
              !token.isEmpty else {
            throw NSError(domain: "AppleAuth", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Apple did not return a valid sign-in token."
            ])
        }
        let user = fullName.map {
            SocialSignInCredentials.User(name: .init(firstName: $0.givenName, lastName: $0.familyName))
        }
        return SocialSignInCredentials(idToken: token, accessToken: nil, nonce: nonce, user: user)
    }

    private static func makeNonce() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
        return Data(bytes).base64EncodedString()
    }

    private func finish(_ result: Result<SocialSignInCredentials, Error>) {
        let pending = continuation
        continuation = nil
        controller = nil
        anchor = nil
        nonce = nil
        attemptID = nil
        pending?.resume(with: result)
    }
}
