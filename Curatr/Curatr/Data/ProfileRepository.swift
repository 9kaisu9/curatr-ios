import Foundation

/// The boundary between the app and Profiles (#91). Two conformances: `SupabaseProfileRepository`
/// against Postgres, and `FakeProfileRepository` for tests and the Simulator builds that have no
/// backend.
///
/// A picture's bytes aren't here: like a List icon's, they go through `PhotoUploads` once the
/// Profile naming them has saved.
protocol ProfileRepository: Sendable {
    /// The signed-in Account's own Profile, to edit, with what only it may know.
    func loadOwnProfile() async throws -> OwnProfile

    /// Saves the signed-in Account's display name, bio and picture, and returns its Profile as
    /// saved. Its Handle changes only through `setHandle`.
    func saveOwnProfile(_ edit: ProfileEdit) async throws -> OwnProfile

    /// Picks or changes the signed-in Account's Handle: free while its Profile isn't public, once
    /// every 30 days while it is. Throws `.handleNotAllowed`, `.handleTaken` or `.renamedTooRecently`.
    func setHandle(_ handle: String) async throws -> OwnProfile

    /// The Handle the first-Public prompt pre-fills: one the Account's own display name yields, or
    /// nil — never one from the name sign-in gave.
    func suggestedHandle() async throws -> String?

    /// The first-Public prompt was shown, so it isn't again.
    func markHandlePrompted() async throws

    /// Any Account's Profile, as anyone sees it, by its Handle in any case. Throws
    /// `.profileNotFound` for a Handle nobody holds, and for a Profile that isn't public — the two
    /// are never told apart (#193).
    func loadProfile(handle: String) async throws -> PublicProfile
}
