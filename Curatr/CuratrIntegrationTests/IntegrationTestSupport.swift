import Foundation
import Supabase
@testable import Curatr

/// Support for `CuratrIntegrationTests`: everything needed to talk to the same local
/// `supabase start` instance `SupabaseConfig` points the app at, without a real Sign in with
/// Apple round trip. The `serviceRoleKey` below is exactly what `supabase start` prints on every
/// run of this project — not a secret in any project-specific sense, same as
/// `SupabaseConfig.anonKey`. JWT signing itself lives in `LocalDevJWT`.
enum IntegrationTestSupport {
    /// `owner@example.com` in `supabase/seed.sql` — owns the seeded List `SeededEntryFixtures`
    /// points at.
    static let ownerAccountID = SeededEntryFixtures.ownerAccountID
    /// `other@example.com` in `supabase/seed.sql` — owns nothing, used to exercise the
    /// cross-account rejection path.
    static let otherAccountID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!

    private static let serviceRoleKey =
        "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImV4cCI6MTk4MzgxMjk5Nn0.EGIM96RAZx35lJzdJsyH-qQwv8Hdp7fsn3W0YpN81IU"

    /// An `AccountSession` for `accountID`, authenticated with a JWT `LocalDevJWT` signs using
    /// the local stack's well-known dev secret — RLS's `auth.uid()` accepts it exactly as it
    /// would a token issued by a real sign-in, since Postgres only ever checks the signature.
    static func accountSession(for accountID: UUID) -> AccountSession {
        AccountSession(accountID: AccountID(rawValue: accountID), fixedAccessToken: LocalDevJWT.accessToken(for: accountID))
    }

    /// Bypasses RLS entirely (the `service_role` key), for seeding/asserting/cleaning up test data
    /// in tables — `list`, `field`, `app_config` — a normal `authenticated` client can't touch.
    ///
    /// The key is pinned as this client's access token, not just its API key. Otherwise the client
    /// sends whatever session the host app last stored for this URL — a signed-in owner's — and
    /// runs as that Account: reads still look right, but every delete matches nothing under RLS,
    /// and tearDowns silently left their rows behind.
    static let serviceRoleClient = SupabaseClient(
        supabaseURL: SupabaseConfig.url,
        supabaseKey: serviceRoleKey,
        options: SupabaseClientOptions(auth: .init(accessToken: { serviceRoleKey }))
    )

    /// The Auth admin API, for a test that needs an Account of its own. `serviceRoleClient` can't
    /// reach it — a client given `accessToken` refuses every `auth` call — so this one is built
    /// without it, its session kept in memory so it never reads or writes the app's stored one.
    static var authAdmin: AuthAdmin { authAdminClient.auth.admin }

    /// Held on to for `authAdmin`, which doesn't keep its client alive itself.
    private static let authAdminClient = SupabaseClient(
        supabaseURL: SupabaseConfig.url,
        supabaseKey: serviceRoleKey,
        options: SupabaseClientOptions(auth: .init(storage: InMemoryAuthStorage()))
    )
}

/// Session storage that forgets everything with the process.
private final class InMemoryAuthStorage: AuthLocalStorage, @unchecked Sendable {
    private var items: [String: Data] = [:]
    private let lock = NSLock()

    func store(key: String, value: Data) throws {
        lock.withLock { items[key] = value }
    }

    func retrieve(key: String) throws -> Data? {
        lock.withLock { items[key] }
    }

    func remove(key: String) throws {
        lock.withLock { items[key] = nil }
    }
}
