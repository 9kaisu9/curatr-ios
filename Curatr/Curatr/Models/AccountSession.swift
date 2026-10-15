import Foundation

/// The one new client-side seam #62 calls for: the signed-in Account's identity and auth token,
/// constructed once at Sign in with Apple and meant to be injected at `init` into whatever
/// consumes it later (the real `EntryRepository`/`EntryExtractor` conformances).
struct AccountSession: Sendable {
    let accountID: AccountID
    /// The Account's access token as it stands now, asked for afresh by every request. Never a
    /// token captured once: whatever holds this session is built once and kept, but an access
    /// token lasts only an hour, so a captured one sends every request after its first renewal
    /// with an expired token until the app is relaunched.
    let accessToken: @Sendable () async throws -> String

    init(accountID: AccountID, accessToken: @escaping @Sendable () async throws -> String) {
        self.accountID = accountID
        self.accessToken = accessToken
    }

    /// A session whose token never changes — one minted for a test, which outlives the test.
    init(accountID: AccountID, fixedAccessToken: String) {
        self.init(accountID: accountID, accessToken: { fixedAccessToken })
    }
}
