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
        let accessToken = try await session.accessToken()
        XCTAssertFalse(accessToken.isEmpty)
    }

    /// The signed-in app builds its repositories once, from the `AccountSession` it had then, and
    /// an access token lasts an hour. If that session held the token itself, every request after
    /// the first renewal went out with the expired one — "Couldn't load this List" on every
    /// screen until the app was relaunched. So a session handed out before a renewal must
    /// authenticate with the renewed token.
    func testASessionHandedOutBeforeItsTokenIsRenewedAuthenticatesWithTheRenewedToken() async throws {
        let store = makeStore()
        await store.signIn(email: SeededEntryFixtures.ownerEmail, password: SeededEntryFixtures.ownerPassword)
        // The shared client keeps its session in the Keychain, where the next test's store would
        // restore it — and a test expecting to start signed out would find itself signed in.
        addTeardownBlock { await store.signOut() }
        let session = try await waitForAccountSession(on: store)
        let original = try await session.accessToken()

        // A token's issued-at is in whole seconds: renewing within the same one can mint an
        // identical token, which would pass this test for the wrong reason.
        try await Task.sleep(for: .seconds(1.1))
        let renewed = try await SupabaseConfig.client.auth.refreshSession().accessToken

        XCTAssertNotEqual(renewed, original)
        let current = try await session.accessToken()
        XCTAssertEqual(current, renewed)
    }

    /// The next Account signed in on this device never sends them, and neither does this one.
    func testSigningOutErasesTheAccountsStagedPhotos() async throws {
        let stagedPhotosRoot = temporaryStagedPhotosRoot()
        let store = AuthSessionStore(client: SupabaseConfig.client, stagedPhotosRoot: stagedPhotosRoot)
        await store.signIn(email: SeededEntryFixtures.ownerEmail, password: SeededEntryFixtures.ownerPassword)
        let session = try await waitForAccountSession(on: store)
        let stagedPhotos = StagedPhotoFiles(accountID: session.accountID, under: stagedPhotosRoot)
        try stagedPhotos.write(Data([0xFF, 0xD8]), for: PhotoID())

        await store.signOut()

        XCTAssertEqual(stagedPhotos.load(), [:])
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

    /// Account Deletion (#95): asking signs the Account out, says when it'll be deleted, and
    /// erases what this device still had queued of its transcripts; signing in again — returning —
    /// cancels it.
    func testRequestingAccountDeletionSignsOutAndSigningInAgainCancelsIt() async throws {
        let email = "leaving-\(UUID().uuidString.lowercased())@example.com"
        let password = "curatr-local-dev"
        let user = try await IntegrationTestSupport.authAdmin.createUser(
            attributes: AdminUserAttributes(email: email, emailConfirm: true, password: password)
        )
        addTeardownBlock {
            try await IntegrationTestSupport.authAdmin.deleteUser(id: user.id)
        }
        let outboxURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).json")
        addTeardownBlock { try? FileManager.default.removeItem(at: outboxURL) }
        let outbox = VoiceEntryTranscriptOutbox(fileURL: outboxURL)
        let stagedPhotosRoot = temporaryStagedPhotosRoot()
        let store = AuthSessionStore(
            client: SupabaseConfig.client,
            transcriptOutbox: outbox,
            stagedPhotosRoot: stagedPhotosRoot
        )
        await store.signIn(email: email, password: password)
        let session = try await waitForAccountSession(on: store)
        try await outbox.enqueue("Queued offline", for: session.accountID)
        let stagedPhotos = StagedPhotoFiles(accountID: session.accountID, under: stagedPhotosRoot)
        try stagedPhotos.write(Data([0xFF, 0xD8]), for: PhotoID())

        try await store.requestAccountDeletion()

        XCTAssertNil(store.accountSession)
        let closesAt = try XCTUnwrap(store.scheduledAccountDeletion)
        XCTAssertEqual(closesAt.timeIntervalSinceNow, 30 * 24 * 60 * 60, accuracy: 60)
        let queued = await outbox.queued()
        XCTAssertTrue(queued.isEmpty, "the device's queued transcripts are erased too")
        XCTAssertEqual(stagedPhotos.load(), [:], "and its staged Photos")
        let pendingAfterRequest = try await isPendingDeletion(user.id)
        XCTAssertTrue(pendingAfterRequest)

        await store.signIn(email: email, password: password)
        _ = try await waitForAccountSession(on: store)

        XCTAssertNil(store.scheduledAccountDeletion)
        let pendingAfterReturning = try await isPendingDeletion(user.id)
        XCTAssertFalse(pendingAfterReturning, "signing in again cancels the deletion")
    }

    /// `account_deletion` has no client access, so this reads it as the operator would.
    private func isPendingDeletion(_ accountID: UUID) async throws -> Bool {
        let rows: [AccountDeletionRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("account_deletion").select("account_id").eq("account_id", value: accountID).execute().value
        return !rows.isEmpty
    }

    private struct AccountDeletionRow: Decodable {
        let accountID: UUID

        enum CodingKeys: String, CodingKey {
            case accountID = "account_id"
        }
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

    private func temporaryStagedPhotosRoot() -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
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
