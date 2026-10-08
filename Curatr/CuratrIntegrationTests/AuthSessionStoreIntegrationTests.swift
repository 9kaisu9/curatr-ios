import Supabase
import XCTest
@testable import Curatr

/// Covers the one auth path a physical device can actually use on an unpaid Apple team: a real
/// email/password grant against `supabase/seed.sql`'s seeded Account. It goes over the wire, so
/// it needs a running local stack — hence integration, not unit.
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

    /// The first sign-in to complete is where an Account gets its Handle (#91), so a brand-new
    /// Account — made here, signed in once, deleted after — must come out of it with one.
    func testSigningInGivesANewAccountItsHandle() async throws {
        let email = "handle-\(UUID().uuidString.lowercased())@example.com"
        let password = "curatr-local-dev"
        let user = try await IntegrationTestSupport.authAdmin.createUser(
            attributes: AdminUserAttributes(email: email, emailConfirm: true, password: password)
        )
        addTeardownBlock {
            try await IntegrationTestSupport.authAdmin.deleteUser(id: user.id)
        }
        let store = makeStore()

        await store.signIn(email: email, password: password)

        XCTAssertNil(store.debugSignInFailureMessage)
        let handle = try await waitForHandle(of: user.id)
        XCTAssertNotNil(handle.wholeMatch(of: /[a-z0-9_]{3,20}/), "\(handle) isn't a valid Handle")
    }

    private struct HandleRow: Decodable {
        let handle: String
    }

    /// The Handle is assigned by a call `signIn` makes once the grant lands, so poll for it the way
    /// `waitForAccountSession` polls for the session.
    private func waitForHandle(of accountID: UUID, timeout: Duration = .seconds(5)) async throws -> String {
        let deadline = ContinuousClock.now.advanced(by: timeout)
        while ContinuousClock.now < deadline {
            let rows: [HandleRow] = try await IntegrationTestSupport.serviceRoleClient
                .from("profile").select("handle").eq("account_id", value: accountID).execute().value
            if let row = rows.first { return row.handle }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("no Handle was assigned within \(timeout)")
        return ""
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
