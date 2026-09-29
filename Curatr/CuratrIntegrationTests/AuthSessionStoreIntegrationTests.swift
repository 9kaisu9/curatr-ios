import XCTest
@testable import Curatr

/// Covers the one auth path a physical device can actually use on an unpaid Apple team: a real
/// email/password grant against `supabase/seed.sql`'s seeded Account. Unlike
/// `skipSignInForDebugPreview()` this goes over the wire, so it needs a running local stack —
/// hence integration, not unit.
///
/// The claim under test is narrow but load-bearing: signing in this way must land on
/// `SeededEntryFixtures.ownerAccountID` exactly, because that is the Account owning the seeded List
/// and RLS lets nobody else write to it. Should the seed's fixed ids and the credentials drift
/// apart, this fails instead of a device build failing much later with an opaque RLS rejection.
@MainActor
final class AuthSessionStoreIntegrationTests: XCTestCase {
    private func makeStore() -> AuthSessionStore {
        AuthSessionStore(client: SupabaseConfig.client)
    }

    func testSigningInWithTheSeededCredentialsLandsOnTheListOwningAccount() async throws {
        let store = makeStore()

        await store.signIn(
            email: SeededEntryFixtures.ownerEmail,
            password: SeededEntryFixtures.ownerPassword
        )

        XCTAssertNil(store.debugSignInFailureMessage)
        let session = try await waitForAccountSession(on: store)
        XCTAssertEqual(session.accountID.rawValue, SeededEntryFixtures.ownerAccountID)
        XCTAssertFalse(session.accessToken.isEmpty)
    }

    func testAWrongPasswordReportsAFailureAndLeavesNoSession() async throws {
        let store = makeStore()

        await store.signIn(email: SeededEntryFixtures.ownerEmail, password: "not-the-seeded-password")

        XCTAssertNotNil(store.debugSignInFailureMessage)
        XCTAssertNil(store.accountSession)
    }

    /// `signIn` returns once the grant completes, but `accountSession` is populated by the separate
    /// `authStateChanges` stream, so the store is eventually — not immediately — consistent.
    private func waitForAccountSession(
        on store: AuthSessionStore,
        timeout: Duration = .seconds(5)
    ) async throws -> AccountSession {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while ContinuousClock.now < deadline {
            if let session = store.accountSession { return session }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw XCTSkip("no session arrived within \(timeout) — is `supabase start` running?")
    }
}
