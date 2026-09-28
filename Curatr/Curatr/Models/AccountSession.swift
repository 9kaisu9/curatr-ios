import Foundation

/// The one new client-side seam #62 calls for: the signed-in Account's identity and auth token,
/// constructed once at Sign in with Apple and meant to be injected at `init` into whatever
/// consumes it later (the real `EntryRepository`/`EntryExtractor` conformances).
struct AccountSession: Sendable {
    let accountID: AccountID
    let accessToken: String
}
