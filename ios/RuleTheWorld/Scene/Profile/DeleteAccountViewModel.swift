import Foundation
import Knit
import KnitMacros
import Observation

@Observable
@MainActor
final class DeleteAccountViewModel {
    private let service: AuthenticatedService
    private let authManager: AuthManager
    var confirmation = ""
    private(set) var isDeleting = false
    private(set) var errorMessage: String?

    @Resolvable<Resolver>
    init(service: AuthenticatedService, authManager: AuthManager) {
        self.service = service
        self.authManager = authManager
    }

    var canDelete: Bool {
        confirmation.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "delete"
    }

    func deleteAccount() async {
        guard canDelete, !isDeleting else { return }
        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false }
        do {
            _ = try await service.deleteAccount()
            await authManager.signOut()
        } catch {
            errorMessage = "Could not delete your account. Check your connection and try again."
        }
    }
}
