import Foundation

/// Who is signed in and the services that go with it, shared by the app's screens and by Siri (#234),
/// which can start the app with no screen at all. Also where Siri leaves the screen it wants opened.
@MainActor
@Observable
final class AppSession {
    static let shared = AppSession()

    let auth = AuthSessionStore(client: SupabaseConfig.client)
    /// The screen Siri opened Curatr on, until the signed-in app has shown it.
    var siriOpening: SiriOpening?

    @ObservationIgnored private var current: AccountServices?

    private init() {}

    /// The services for `session`, the same ones for as long as that Account stays signed in.
    func services(for session: AccountSession) -> AccountServices {
        if let current, current.accountSession.accountID == session.accountID { return current }
        let services = AccountServices(accountSession: session)
        current = services
        return services
    }

    /// Dropped on sign-out, so signing in again — as the same Account, even — starts afresh, and what
    /// Siri left for one Account never opens on another.
    func forgetServices() {
        current = nil
        siriOpening = nil
    }

    /// The signed-in Account's, for Siri; nil when nobody is. Waits for the Keychain's session first,
    /// since Siri may only just have started the app.
    func siriBackend() async -> SiriBackend? {
        await auth.waitUntilRestored()
        return auth.accountSession.map { services(for: $0).siri }
    }
}
