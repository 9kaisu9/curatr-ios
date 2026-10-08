import Foundation

/// A fake `ProfileRepository` conformance: no network, no backend. Holds the signed-in Account's
/// own Profile and whichever others it's given, so the Profile screens run on the Simulator.
actor FakeProfileRepository: ProfileRepository {
    private var ownProfile: Profile
    private var others: [String: PublicProfile]

    init(
        ownProfile: Profile = Profile(handle: "kaisu", displayName: "Kai Su", bio: nil, picture: nil),
        others: [PublicProfile] = []
    ) {
        self.ownProfile = ownProfile
        self.others = Dictionary(uniqueKeysWithValues: others.map { ($0.profile.handle, $0) })
    }

    func loadOwnProfile() async throws -> Profile {
        ownProfile
    }

    func saveOwnProfile(_ edit: ProfileEdit) async throws -> Profile {
        guard edit.issues.isEmpty else { throw ProfileRepositoryError.saveFailed }
        ownProfile.displayName = edit.savedDisplayName
        ownProfile.bio = edit.savedBio
        ownProfile.picture = edit.picture
        return ownProfile
    }

    /// The Account's own Profile shows with no Lists: this fake knows nothing of its Lists.
    func loadProfile(handle: String) async throws -> PublicProfile {
        let handle = handle.lowercased()
        if handle == ownProfile.handle { return PublicProfile(profile: ownProfile, lists: []) }
        guard let profile = others[handle] else { throw ProfileRepositoryError.profileNotFound }
        return profile
    }
}
