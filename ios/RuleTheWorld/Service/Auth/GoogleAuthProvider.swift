import Foundation
import GoogleSignIn
import UIKit

/// Credentials returned by a native social sign-in, ready to hand to the server.
struct SocialSignInCredentials {
    let idToken: String
    let accessToken: String?
    var nonce: String?
    var user: User?

    struct User: Encodable {
        let name: Name
    }

    struct Name: Encodable {
        let firstName: String?
        let lastName: String?
    }
}

enum SocialAuthError: LocalizedError {
    case cancelled
    case missingTokens

    var errorDescription: String? {
        switch self {
        case .cancelled:
            "Sign in was cancelled."
        case .missingTokens:
            "Google did not return the required sign-in tokens."
        }
    }
}

/// Abstraction over a native social provider so view models stay testable and
/// SDK types stay out of the rest of the app.
@MainActor
protocol SocialAuthProviding {
    func signIn(presenting: UIViewController) async throws -> SocialSignInCredentials
    func signOut()
}

@MainActor
final class GoogleAuthProvider: SocialAuthProviding {
    func signIn(presenting: UIViewController) async throws -> SocialSignInCredentials {
        do {
            let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenting)
            guard let idToken = result.user.idToken?.tokenString else {
                throw SocialAuthError.missingTokens
            }
            return SocialSignInCredentials(
                idToken: idToken,
                accessToken: result.user.accessToken.tokenString
            )
        } catch let error as GIDSignInError where error.code == .canceled {
            throw SocialAuthError.cancelled
        }
    }

    func signOut() {
        GIDSignIn.sharedInstance.signOut()
    }
}
