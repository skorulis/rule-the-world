import Foundation
import Observation

@Observable
@MainActor
final class AuthManager {
    private let service: AuthService
    private let authenticatedService: AuthenticatedService
    private let tokenStore: AuthTokenStore
    private let database: AppDatabase
    private let visitStore: HexInfoStore
    private let profileStore: ProfileSummaryStore?
    private(set) var isSignedIn: Bool
    private(set) var needsBannerSetup = false
    private(set) var cleanupError: String?
    private(set) var isTransitioning = false
    private(set) var sessionID = UUID()
    private let defaults: UserDefaults?
    private let stopAccountWork: () -> Void
    private let startAccountWork: () -> Void
    private var transitionID = UUID()
    private(set) var isCleaningUp = false
    private let eraseDatabase: @Sendable () throws -> Void
    static let cleanupRequiredKey = "account-database-cleanup-required"

    init(
        service: AuthService, authenticatedService: AuthenticatedService,
        tokenStore: AuthTokenStore, database: AppDatabase,
        visitStore: HexInfoStore? = nil,
        profileStore: ProfileSummaryStore? = nil,
        defaults: UserDefaults? = nil,
        stopAccountWork: @escaping () -> Void = {},
        startAccountWork: @escaping () -> Void = {},
        eraseDatabase: (@Sendable () throws -> Void)? = nil
    ) {
        self.service = service
        self.authenticatedService = authenticatedService
        self.tokenStore = tokenStore
        self.database = database
        self.visitStore = visitStore ?? HexInfoStore(database: database)
        self.profileStore = profileStore
        self.defaults = defaults
        self.stopAccountWork = stopAccountWork
        self.startAccountWork = startAccountWork
        self.eraseDatabase = eraseDatabase ?? { try database.erase() }
        self.isSignedIn = tokenStore.token != nil
        if defaults?.bool(forKey: Self.cleanupRequiredKey) == true || tokenStore.token == nil {
            beginLogout()
            do {
                try self.eraseDatabase()
                finishCleanup(error: nil)
            } catch {
                finishCleanup(error: error)
            }
        }
    }

    func signIn(email: String, password: String) async throws {
        try await login { (try await self.service.signIn(email: email, password: password), false) }
    }

    func signUp(name: String, email: String, password: String) async throws {
        try await login {
            (try await self.service.signUp(name: name, email: email, password: password), true)
        }
    }

    func signInWithApple(credentials: SocialSignInCredentials) async throws {
        try await login {
            let result = try await self.service.signInWithApple(credentials: credentials)
            return (result.token, result.isNewUser)
        }
    }

    func signInWithGoogle(idToken: String, accessToken: String?) async throws {
        try await login {
            let result = try await self.service.signInWithGoogle(idToken: idToken, accessToken: accessToken)
            return (result.token, result.isNewUser)
        }
    }

    private func login(authenticate: () async throws -> (token: String, needsBanner: Bool)) async throws {
        guard !isTransitioning, !isSignedIn else { throw CancellationError() }
        if cleanupError != nil { await signOut() }
        guard cleanupError == nil else { throw URLError(.cannotWriteToFile) }
        guard !isTransitioning, !isSignedIn else { throw CancellationError() }
        let id = UUID()
        transitionID = id
        isTransitioning = true
        defer { if transitionID == id { isTransitioning = false } }
        var didBeginRestoration = false
        do {
            let auth = try await authenticate()
            try Task.checkCancellation()
            guard transitionID == id else { throw CancellationError() }
            defaults?.set(true, forKey: Self.cleanupRequiredKey)
            database.session.beginRestoration()
            didBeginRestoration = true
            tokenStore.save(auth.token)
            let visits = try await authenticatedService.fetchVisits()
            try Task.checkCancellation()
            guard transitionID == id else { throw CancellationError() }
            try await visitStore.restore(visits)
            try Task.checkCancellation()
            guard transitionID == id else { throw CancellationError() }
            defaults?.removeObject(forKey: Self.cleanupRequiredKey)
            database.session.activate()
            needsBannerSetup = auth.needsBanner
            sessionID = UUID()
            isSignedIn = true
            startAccountWork()
        } catch {
            if transitionID == id, didBeginRestoration { await signOut() }
            throw error
        }
    }

    func completeBannerSetup() {
        needsBannerSetup = false
    }

    func signOut() async {
        guard !isCleaningUp else { return }
        beginLogout()
        let erase = eraseDatabase
        do {
            try await Task.detached { try erase() }.value
            finishCleanup(error: nil)
        } catch {
            finishCleanup(error: error)
        }
    }

    private func beginLogout() {
        isCleaningUp = true
        transitionID = UUID()
        isTransitioning = true
        defaults?.set(true, forKey: Self.cleanupRequiredKey)
        database.session.invalidate()
        isSignedIn = false
        needsBannerSetup = false
        sessionID = UUID()
        // Runs while the session token is still available so services can make
        // final authenticated calls (e.g. unregistering the device token).
        stopAccountWork()
        tokenStore.clear()
        profileStore?.clear()
        visitStore.clearCache()
    }

    private func finishCleanup(error: Error?) {
        isCleaningUp = false
        isTransitioning = false
        if error == nil {
            cleanupError = nil
            defaults?.removeObject(forKey: Self.cleanupRequiredKey)
        } else {
            cleanupError = "Could not clear local account data. Retry before signing in."
        }
    }
}
