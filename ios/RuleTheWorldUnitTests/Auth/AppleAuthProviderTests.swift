import Foundation
import Testing
@testable import RuleTheWorld

@MainActor
struct AppleAuthProviderTests {
    @Test func credentialsPreserveNameAndNonceWithoutAccessToken() throws {
        var name = PersonNameComponents()
        name.givenName = "Alex"
        name.familyName = "Smith"
        let credentials = try AppleAuthProvider.credentials(
            identityToken: Data("apple-token".utf8), fullName: name, nonce: "nonce"
        )
        #expect(credentials.idToken == "apple-token")
        #expect(credentials.accessToken == nil)
        #expect(credentials.nonce == "nonce")
        #expect(credentials.user?.name.firstName == "Alex")
        #expect(credentials.user?.name.lastName == "Smith")
    }

    @Test func repeatAuthorizationDoesNotRequireName() throws {
        let credentials = try AppleAuthProvider.credentials(
            identityToken: Data("apple-token".utf8), fullName: nil, nonce: "nonce"
        )
        #expect(credentials.user == nil)
    }

    @Test func missingEmptyOrInvalidTokensFail() {
        let tokens: [Data?] = [nil, Data(), Data([0xFF])]
        for token in tokens {
            #expect(throws: (any Error).self) {
                try AppleAuthProvider.credentials(identityToken: token, fullName: nil, nonce: "nonce")
            }
        }
    }
}
