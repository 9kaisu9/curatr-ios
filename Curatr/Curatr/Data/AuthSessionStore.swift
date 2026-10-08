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
            for await (event, session) in await client.auth.authStateChanges {
                self.accountSession = session.map(Self.accountSession(for:))
                // A session restored at launch belongs to an Account that may never have had its
                // Profile created — its first sign-in's call failing, say — so it gets another go.
                // Apple's name is long gone by then; the Handle comes from whatever sign-in recorded.
                if event == .initialSession, session != nil {
                    await self.ensureProfile(displayName: nil)
                }
            }
        }
    }

    /// Exchanges an Apple identity token for a Supabase session. Throws nothing back to the
    /// caller — `signInFailure` is how `SignInView` learns a failed/cancelled attempt happened,
    /// since a thrown error here never leaves partial Account state behind to clean up.
    ///
    /// `displayName` is the name Apple gave, which it does only on an Account's very first
    /// authorization and only to the app — never inside the identity token. It names the Account's
    /// Handle and Profile (#91), so it's handed to the server here or never.
    func signIn(idToken: String, rawNonce: String, displayName: String?) async {
        signInFailure = nil
        do {
            _ = try await client.auth.signInWithIdToken(
                credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: rawNonce)
            )
        } catch {
            signInFailure = .classify(error)
            return
        }
        await ensureProfile(displayName: displayName)
    }

    /// Gives the signed-in Account its Profile and Handle if it has none yet; a no-op for one that
    /// does (`ensure_profile`). A failure doesn't fail sign-in: the next launch tries again.
    private func ensureProfile(displayName: String?) async {
        _ = try? await client.rpc("ensure_profile", params: EnsureProfileParams(displayName: displayName)).execute()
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
    /// seeded by `supabase/seed.sql`. A real password grant, so the session comes back signed by
    /// whichever project `SupabaseConfig` points at, deployed ones included. That's what lets a
    /// physical device reach a real backend on an unpaid Apple team: no Sign in with Apple call
    /// means no entitlement to provision (#75).
    ///
    /// No listener juggling needed — `authStateChanges` delivers this session like any other.
    func signIn(email: String, password: String) async {
        debugSignInFailureMessage = nil
        do {
            _ = try await client.auth.signIn(email: email, password: password)
        } catch {
            debugSignInFailureMessage = error.localizedDescription
            return
        }
        await ensureProfile(displayName: nil)
    }

    /// Provisional, until a real Account screen owns signing out: lets a developer get back to
    /// `SignInView` and sign in again, since a restored Keychain session otherwise skips
    /// it on every launch. Clears the stored session even if the server can't be reached.
    func signOut() async {
        try? await client.auth.signOut(scope: .local)
        accountSession = nil
    }
    #endif
}

private struct EnsureProfileParams: Encodable {
    /// Left out when nil, so `ensure_profile` falls back to its default.
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case displayName = "p_display_name"
    }
}
