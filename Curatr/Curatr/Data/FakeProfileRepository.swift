import Foundation

/// A fake `ProfileRepository` conformance: no network, no backend. Holds the signed-in Account's
/// own Profile and whichever others it's given, so the Profile screens run on the Simulator.
actor FakeProfileRepository: ProfileRepository {
    private var own: OwnProfile
    private var others: [String: PublicProfile]

    init(
        own: OwnProfile = OwnProfile(
            profile: Profile(handle: "user_k4i5u7x2qa", displayName: nil, bio: nil, picture: nil),
            signedInName: "Kai Su",
            isPublic: false,
            renamableFrom: nil,
            handlePrompted: false
        ),
        others: [PublicProfile] = []
    ) {
        self.own = own
        self.others = Dictionary(uniqueKeysWithValues: others.map { ($0.profile.handle, $0) })
    }

    /// The Account's own Profile public, as if it owned a Public List.
    static func publicProfile() -> FakeProfileRepository {
        FakeProfileRepository(own: OwnProfile(
            profile: Profile(handle: "user_k4i5u7x2qa", displayName: nil, bio: nil, picture: nil),
            signedInName: "Kai Su",
            isPublic: true,
            renamableFrom: nil,
            handlePrompted: false
        ))
    }

    func loadOwnProfile() async throws -> OwnProfile {
        own
    }

    func saveOwnProfile(_ edit: ProfileEdit) async throws -> OwnProfile {
        guard edit.issues.isEmpty else { throw ProfileRepositoryError.saveFailed }
        own.profile.displayName = edit.savedDisplayName
        own.profile.bio = edit.savedBio
        own.profile.picture = edit.picture
        return own
    }

    /// As the backend: its shape, then whether another Account has it, then the 30-day limit while
    /// public. This fake knows nothing of reserved words or held Handles.
    func setHandle(_ handle: String) async throws -> OwnProfile {
        let handle = HandleChoice.normalized(handle)
        guard HandleChoice.issue(with: handle) == nil else { throw ProfileRepositoryError.handleNotAllowed }
        guard handle != own.profile.handle else { return own }
        guard others[handle] == nil else { throw ProfileRepositoryError.handleTaken }
        if let renamableFrom = own.renamableFrom, renamableFrom > .now { throw ProfileRepositoryError.renamedTooRecently }
        own.profile = Profile(handle: handle, displayName: own.profile.displayName, bio: own.profile.bio, picture: own.profile.picture)
        if own.isPublic { own.renamableFrom = Date.now.addingTimeInterval(30 * 24 * 60 * 60) }
        own.handlePrompted = true
        return own
    }

    func suggestedHandle() async throws -> String? {
        guard let name = own.profile.displayName else { return nil }
        let slug = String(name.lowercased().unicodeScalars.filter { CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789_").contains($0) }.map(Character.init).prefix(20))
        return HandleChoice.issue(with: slug) == nil && slug != own.profile.handle ? slug : nil
    }

    func markHandlePrompted() async throws {
        own.handlePrompted = true
    }

    /// The Account's own Profile shows with no Lists, and only while it's public: this fake knows
    /// nothing of its Lists.
    func loadProfile(handle: String) async throws -> PublicProfile {
        let handle = handle.lowercased()
        if handle == own.profile.handle, own.isPublic { return PublicProfile(profile: own.profile, lists: []) }
        guard let profile = others[handle] else { throw ProfileRepositoryError.profileNotFound }
        return profile
    }
}
