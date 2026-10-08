import Foundation

/// The boundary between the app and Profiles (#91). Two conformances: `SupabaseProfileRepository`
/// against Postgres, and `FakeProfileRepository` for tests and the Simulator builds that have no
/// backend.
///
/// A picture's bytes aren't here: like a List icon's, they go through `PhotoUploads` once the
/// Profile naming them has saved.
protocol ProfileRepository: Sendable {
    /// The signed-in Account's own Profile, to edit.
    func loadOwnProfile() async throws -> Profile

    /// Saves the signed-in Account's display name, bio and picture, and returns the Profile as
    /// saved. Its Handle never changes.
    func saveOwnProfile(_ edit: ProfileEdit) async throws -> Profile

    /// Any Account's Profile, as anyone sees it, by its Handle in any case. Throws
    /// `.profileNotFound` for a Handle nobody holds.
    func loadProfile(handle: String) async throws -> PublicProfile
}
