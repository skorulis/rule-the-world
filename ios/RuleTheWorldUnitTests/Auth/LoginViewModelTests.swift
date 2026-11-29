import ASKCore
import Foundation
import Testing
import UIKit
@testable import RuleTheWorld

@MainActor
private final class StubSocialAuth: AppleAuthProviding {
    var result: Result<SocialSignInCredentials, Error> = .success(
        SocialSignInCredentials(idToken: "google-id-token", accessToken: "google-access-token")
    )
    var onSignIn: (() async -> Void)?
    private(set) var signInCalls = 0
    private(set) var signOutCalls = 0

    func signIn(presenting: UIViewController) async throws -> SocialSignInCredentials {
        signInCalls += 1
        await onSignIn?()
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
        socialAuth: StubSocialAuth = StubSocialAuth(),
        appleAuth: StubSocialAuth = StubSocialAuth(),
        responseBody: String = "{\"visits\":[]}"
    ) throws -> (model: LoginViewModel, manager: AuthManager) {
        let session = FakeURLSession { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["set-auth-token": "token"]
            )!
            return (Data(responseBody.utf8), response)
        }
        let tokenStore = AuthTokenStore(keyValueStore: InMemoryKeyValueStore())
        let manager = AuthManager(
            service: AuthService(urlSession: session),
            authenticatedService: AuthenticatedService(tokenStore: tokenStore, urlSession: session),
            tokenStore: tokenStore,
            database: try AppDatabase.inMemory()
        )
        return (LoginViewModel(authManager: manager, socialAuth: socialAuth, appleAuth: appleAuth), manager)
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

    @Test func appleSignInUsesAppleProvider() async throws {
        let apple = StubSocialAuth()
        let google = StubSocialAuth()
        let (model, manager) = try makeModel(socialAuth: google, appleAuth: apple)
        await model.signInWithApple(presenting: UIViewController())
        #expect(manager.isSignedIn)
        #expect(apple.signInCalls == 1)
        #expect(google.signInCalls == 0)
        #expect(!model.isLoading)
        #expect(model.errorMessage == nil)
    }

    @Test func appleNewAccountRestoresSessionAndNeedsBannerSetup() async throws {
        let createdAt = ISO8601DateFormatter().string(from: Date())
        let (model, manager) = try makeModel(
            responseBody: "{\"visits\":[],\"user\":{\"createdAt\":\"\(createdAt)\"}}"
        )
        await model.signInWithApple(presenting: UIViewController())
        #expect(manager.isSignedIn)
        #expect(manager.needsBannerSetup)
    }

    @Test func appleExistingAccountSkipsBannerSetup() async throws {
        let (model, manager) = try makeModel(
            responseBody: "{\"visits\":[],\"user\":{\"createdAt\":\"2020-01-01T00:00:00Z\"}}"
        )
        await model.signInWithApple(presenting: UIViewController())
        #expect(manager.isSignedIn)
        #expect(!manager.needsBannerSetup)
    }

    @Test func appleCancellationIsSilent() async throws {
        let apple = StubSocialAuth()
        apple.result = .failure(SocialAuthError.cancelled)
        let (model, manager) = try makeModel(appleAuth: apple)
        await model.signInWithApple(presenting: UIViewController())
        #expect(!manager.isSignedIn)
        #expect(!model.isLoading)
        #expect(model.errorMessage == nil)
    }

    @Test func appleFailureResetsLoading() async throws {
        let (model, manager) = try makeModel(status: 401)
        await model.signInWithApple(presenting: UIViewController())
        #expect(!manager.isSignedIn)
        #expect(!model.isLoading)
        #expect(model.errorMessage != nil)
    }

    @Test func appleCompletionAfterLogoutCannotSignIn() async throws {
        let apple = StubSocialAuth()
        let (model, manager) = try makeModel(appleAuth: apple)
        apple.onSignIn = { await manager.signOut() }
        await model.signInWithApple(presenting: UIViewController())
        #expect(!manager.isSignedIn)
        #expect(model.errorMessage == nil)
        #expect(!model.isLoading)
    }

    @Test func appleDuplicateTapDoesNotStartAnotherProvider() async throws {
        let apple = StubSocialAuth()
        let (model, _) = try makeModel(appleAuth: apple)
        apple.onSignIn = { await model.signInWithApple(presenting: UIViewController()) }
        await model.signInWithApple(presenting: UIViewController())
        #expect(apple.signInCalls == 1)
        #expect(!model.isLoading)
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
