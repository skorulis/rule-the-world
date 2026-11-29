import ASKCore
import Foundation
import Testing
import UIKit
@testable import RuleTheWorld

@MainActor
private final class StubSocialAuth: SocialAuthProviding {
    var result: Result<SocialSignInCredentials, Error> = .success(
        SocialSignInCredentials(idToken: "google-id-token", accessToken: "google-access-token")
    )
    private(set) var signInCalls = 0
    private(set) var signOutCalls = 0

    func signIn(presenting: UIViewController) async throws -> SocialSignInCredentials {
        signInCalls += 1
        return try result.get()
    }

    func signOut() {
        signOutCalls += 1
    }
}

@MainActor
struct LoginViewModelTests {
    private func makeModel(
        status: Int = 200,
        socialAuth: StubSocialAuth = StubSocialAuth()
    ) throws -> (model: LoginViewModel, manager: AuthManager) {
        let session = FakeURLSession { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["set-auth-token": "token"]
            )!
            return (Data("{\"visits\":[]}".utf8), response)
        }
        let tokenStore = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        let manager = AuthManager(
            service: AuthService(urlSession: session),
            authenticatedService: AuthenticatedService(tokenStore: tokenStore, urlSession: session),
            tokenStore: tokenStore,
            database: try AppDatabase.inMemory()
        )
        return (LoginViewModel(authManager: manager, socialAuth: socialAuth), manager)
    }

    @Test func cannotSubmitWithEmptyFields() throws {
        let (model, _) = try makeModel()
        #expect(model.canSubmit == false)

        model.email = "a@b.c"
        #expect(model.canSubmit == false)

        model.password = "pw"
        #expect(model.canSubmit == true)
    }

    @Test func signUpModeRequiresName() throws {
        let (model, _) = try makeModel()
        model.isSignUpMode = true
        model.email = "a@b.c"
        model.password = "pw"

        #expect(model.canSubmit == false)

        model.name = "Alex"
        #expect(model.canSubmit == true)
        #expect(model.submitTitle == "Sign up")
        #expect(model.modeToggleTitle == "Already have an account? Sign in")
    }

    @Test func submitCallsSignInAndClearsError() async throws {
        let (model, _) = try makeModel()
        model.email = "a@b.c"
        model.password = "pw"

        await model.submit()

        #expect(model.errorMessage == nil)
        #expect(model.isLoading == false)
    }

    @Test func submitFailureSetsErrorMessage() async throws {
        let (model, _) = try makeModel(status: 401)
        model.email = "a@b.c"
        model.password = "bad"

        await model.submit()

        #expect(model.errorMessage == AuthError.invalidCredentials.localizedDescription)
        #expect(model.isLoading == false)
    }

    @Test func toggleModeClearsError() async throws {
        let (model, _) = try makeModel(status: 401)
        model.email = "a@b.c"
        model.password = "bad"
        await model.submit()
        #expect(model.errorMessage != nil)

        model.toggleMode()

        #expect(model.errorMessage == nil)
        #expect(model.isSignUpMode == true)
    }

    @Test func googleSignInAuthenticatesAndSignsIn() async throws {
        let (model, manager) = try makeModel()

        await model.signInWithGoogle(presenting: UIViewController())

        #expect(model.errorMessage == nil)
        #expect(model.isLoading == false)
        #expect(manager.isSignedIn)
    }

    @Test func googleSignInCancelledShowsNoError() async throws {
        let socialAuth = StubSocialAuth()
        socialAuth.result = .failure(SocialAuthError.cancelled)
        let (model, manager) = try makeModel(socialAuth: socialAuth)

        await model.signInWithGoogle(presenting: UIViewController())

        #expect(model.errorMessage == nil)
        #expect(model.isLoading == false)
        #expect(!manager.isSignedIn)
    }

    @Test func googleSignInFailureSetsErrorMessage() async throws {
        let socialAuth = StubSocialAuth()
        socialAuth.result = .failure(SocialAuthError.missingTokens)
        let (model, manager) = try makeModel(socialAuth: socialAuth)

        await model.signInWithGoogle(presenting: UIViewController())

        #expect(model.errorMessage == SocialAuthError.missingTokens.localizedDescription)
        #expect(model.isLoading == false)
        #expect(!manager.isSignedIn)
    }
}
