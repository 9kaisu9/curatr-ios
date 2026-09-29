import Foundation
import Supabase

/// Owns Curatr's one Supabase auth session and turns it into an `AccountSession` for whatever
/// later consumes one. `supabase-swift` persists the session to the Keychain itself and restores
/// it on launch, surfacing that restore (and every subsequent sign-in/sign-out) through
/// `authStateChanges` — this store just mirrors that stream into `accountSession` so `SignInView`
/// has something to gate on.
@MainActor
@Observable
final class AuthSessionStore {
    private(set) var accountSession: AccountSession?
    private(set) var signInFailure: SignInWithAppleFailure?

    private let client: SupabaseClient
    private var authStateTask: Task<Void, Never>?

    init(client: SupabaseClient) {
        self.client = client
        authStateTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for await (_, session) in await client.auth.authStateChanges {
                self.accountSession = session.map(Self.accountSession(for:))
            }
        }
    }

    /// Exchanges an Apple identity token for a Supabase session. Throws nothing back to the
    /// caller — `signInFailure` is how `SignInView` learns a failed/cancelled attempt happened,
    /// since a thrown error here never leaves partial Account state behind to clean up.
    func signIn(idToken: String, rawNonce: String) async {
        signInFailure = nil
        do {
            _ = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: rawNonce)
            )
        } catch {
            signInFailure = .classify(error)
        }
    }

    /// Called directly by `SignInView` when Apple's own sheet fails or is cancelled, before this
    /// store ever gets a token to exchange.
    func recordSignInFailure(_ error: Error) {
        signInFailure = .classify(error)
    }

    private static func accountSession(for session: Session) -> AccountSession {
        AccountSession(accountID: AccountID(rawValue: session.user.id), accessToken: session.accessToken)
    }

    #if DEBUG
    /// Why a failed debug sign-in doesn't reuse `signInFailure`: that type's copy names Sign in
    /// with Apple specifically, and this path never touches it. The raw error is deliberate — the
    /// audience is a developer pointing a build at a backend, who needs to see what the server
    /// actually said.
    private(set) var debugSignInFailureMessage: String?

    /// Signs in with an email/password Account — `SeededEntryFixtures.ownerEmail` and friends are
    /// seeded by `supabase/seed.sql`. Unlike `skipSignInForDebugPreview()` this is a real password
    /// grant, so the session comes back signed by whichever project `SupabaseConfig` points at,
    /// deployed ones included. That's what lets a physical device reach a real backend on an unpaid
    /// Apple team: no Sign in with Apple call means no entitlement to provision (#75).
    ///
    /// No listener juggling needed — `authStateChanges` delivers this session like any other.
    func signIn(email: String, password: String) async {
        debugSignInFailureMessage = nil
        do {
            _ = try await client.auth.signIn(email: email, password: password)
        } catch {
            debugSignInFailureMessage = error.localizedDescription
        }
    }

    /// Bypasses Sign in with Apple entirely — for local development on a personal (unpaid) Apple
    /// Developer team, which can't provision the `com.apple.developer.applesignin` entitlement at
    /// all, so the real flow can never succeed there. Never compiled into a Release build. Cancels
    /// the live `authStateChanges` listener first so a later Supabase auth event can't overwrite
    /// the stub session back to `nil`.
    ///
    /// Offline, so it only works against the local stack `LocalDevJWT` signs for — reach a deployed
    /// project with `signIn(email:password:)` instead.
    ///
    /// Signs in as `SeededEntryFixtures.ownerAccountID` specifically, with a JWT `LocalDevJWT`
    /// signs against the local Supabase stack's own dev secret — not a random id — so this lines
    /// up with `supabase/seed.sql`'s test List and a `REAL_BACKEND` save actually succeeds, rather
    /// than failing RLS as some account that owns nothing.
    func skipSignInForDebugPreview() {
        authStateTask?.cancel()
        accountSession = AccountSession(
            accountID: AccountID(rawValue: SeededEntryFixtures.ownerAccountID),
            accessToken: LocalDevJWT.accessToken(for: SeededEntryFixtures.ownerAccountID)
        )
    }
    #endif
}
