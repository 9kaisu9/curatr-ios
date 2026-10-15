import Foundation

/// The boundary between the app and Sharing's named grants and Watch (#88). Two conformances:
/// `SupabaseSharingRepository` against Postgres, and `FakeSharingRepository` for tests and the
/// Simulator builds that have no backend.
///
/// Changing Visibility, and regenerating the Share Link it implies, are List identity writes, so
/// they stay on `SchemaRepository` (ADR-0008). Everything here is about who else reaches a List —
/// including reading the current Share Link, to hand it out.
protocol SharingRepository: Sendable {
    // MARK: Owner

    /// Generates a single-use grant-link of `permission` for one invitee. It expires after
    /// `app_config.grant_link_lifetime`. Owner-only: throws `.listNotFound` for a List the caller doesn't own.
    func createGrantLink(for listID: ListID, permission: Permission) async throws -> SharingLink

    /// The current Share Link of one of the caller's Public Lists, or nil for a Private one.
    func loadShareLink(for listID: ListID) async throws -> SharingLink?

    /// Who holds a grant on one of the caller's Lists, and who Watches it through its Share Link.
    func loadMembership(for listID: ListID) async throws -> Membership

    /// Removes one Account's grant, leaving everyone else's alone.
    func revokeGrant(on listID: ListID, from accountID: AccountID) async throws

    // MARK: Anyone holding a link

    /// What the link shows before anything is claimed or Watched. Needs no sign-in, and leaves no
    /// record. Throws `.linkNotFound` for one that's expired, already claimed or regenerated.
    func open(_ link: SharingLink) async throws -> SharedListPreview

    /// Where the preview `open` shows fetches its Photos from: signed on the strength of the link,
    /// since whoever is previewing can't see the List yet (#107). Signed out too.
    func photoStore(for link: SharingLink) -> PhotoStore

    /// Claims a grant-link or Watches through a Share Link, whichever `link` is, and returns its List.
    /// Requires sign-in.
    func watch(_ link: SharingLink) async throws -> ListID

    // MARK: Watcher

    /// Every List the caller Watches, newest first, dead tiles included.
    func loadWatchedLists() async throws -> [WatchedList]

    /// Gives up a List that still works: the caller's Watch of it, and their named grant on it if
    /// they hold one — Leave List, or Stop Watching for one reached through its Share Link. Doing
    /// it again succeeds.
    func leave(_ listID: ListID) async throws

    /// Takes a List out of the caller's Watched Lists — how a dead tile is dismissed.
    func dismissWatch(of listID: ListID) async throws
}
