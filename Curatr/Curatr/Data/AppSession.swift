import Foundation

/// Who is signed in and the services that go with it, shared by the app's screens and by Siri (#234),
/// which can start the app with no screen at all. Also where Siri leaves the screen it wants opened.
@MainActor
@Observable
final class AppSession {
    static let shared = AppSession()

    let auth = AuthSessionStore(client: SupabaseConfig.client)
    /// Where Siri or a shortcut opened Curatr to go, until the signed-in app has gone there.
    var routeFromSiri: ListRoute?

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
        routeFromSiri = nil
    }

    /// The Lists the signed-in Account can add to, for Siri; nil when nobody is signed in. Waits for the
    /// Keychain's session first, since Siri may only just have started the app.
    func editableLists() async throws -> EditableLists? {
        await auth.waitUntilRestored()
        guard let services = auth.accountSession.map(services(for:)) else { return nil }
        async let owned = services.schemaRepository.loadOwnedLists()
        async let watched = services.sharingRepository.loadWatchedLists()
        return try await EditableLists(owned: owned, watched: watched)
    }

    /// The Fields of one of those Lists, for Siri's card.
    func schema(of list: ListSummary) async throws -> SchemaDraft {
        guard let services = auth.accountSession.map(services(for:)) else { throw SchemaRepositoryError.listNotFound }
        return try await services.schemaRepository.load(listID: list.id)
    }
}
