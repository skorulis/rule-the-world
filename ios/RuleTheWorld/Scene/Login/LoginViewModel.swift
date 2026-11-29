import ASKCore
import Foundation
import Knit
import KnitMacros
import Observation
import UIKit

@Observable
@MainActor
final class LoginViewModel {
    var email = ""
    var password = ""
    var name = ""
    var isSignUpMode = false
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    private let authManager: AuthManager
    private let socialAuth: SocialAuthProviding

    @Resolvable<Resolver>
    init(authManager: AuthManager, socialAuth: SocialAuthProviding) {
        self.authManager = authManager
        self.socialAuth = socialAuth
    }

    var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
            && (!isSignUpMode || !name.trimmingCharacters(in: .whitespaces).isEmpty)
    }

    var submitTitle: String {
        isSignUpMode ? "Sign up" : "Sign in"
    }

    var modeToggleTitle: String {
        isSignUpMode ? "Already have an account? Sign in" : "Need an account? Sign up"
    }

    func toggleMode() {
        isSignUpMode.toggle()
        errorMessage = nil
    }

    func submit() async {
        guard canSubmit, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            if isSignUpMode {
                try await authManager.signUp(
                    name: name.trimmingCharacters(in: .whitespaces),
                    email: email.trimmingCharacters(in: .whitespaces),
                    password: password
                )
            } else {
                try await authManager.signIn(
                    email: email.trimmingCharacters(in: .whitespaces),
                    password: password
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func signInWithGoogle(presenting: UIViewController? = nil) async {
        guard !isLoading else { return }
        guard let presenter = presenting ?? Self.topViewController() else {
            errorMessage = "Could not start Google sign in. Try again."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let credentials = try await socialAuth.signIn(presenting: presenter)
            try await authManager.signInWithGoogle(
                idToken: credentials.idToken,
                accessToken: credentials.accessToken
            )
        } catch SocialAuthError.cancelled {
            // User dismissed the Google sheet — nothing to report.
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes
            .first { $0.activationState == .foregroundActive }?.windows
            .first { $0.isKeyWindow }
            ?? scenes.flatMap(\.windows).first { $0.isKeyWindow }
        var controller = window?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
}
