import Foundation

/// How an Account is named wherever it's mentioned to someone else — chiefly as the owner of a
/// List they're looking at, which leads to its Profile.
struct ProfileSummary: Hashable, Sendable {
    let handle: String
    let displayName: String?

    /// Its display name, else its Handle — never anything else it signed in with.
    var name: String {
        displayName ?? "@\(handle)"
    }
}

/// A Handle names one Account, for good — so it identifies one wherever a sheet opens its Profile.
extension ProfileSummary: Identifiable {
    var id: String { handle }
}

/// An Account's Profile (CONTEXT.md): its Handle, which never changes, and what the Account edits
/// itself — display name, bio, profile picture. nil is unset throughout: no name goes by the
/// Handle, no picture shows the default icon.
struct Profile: Equatable, Sendable {
    let handle: String
    var displayName: String?
    var bio: String?
    /// Held as a List's photo icon is: its bytes in the `photo` bucket under this id, uploaded
    /// through `PhotoUploads` once the Profile saves.
    var picture: PhotoID?

    var summary: ProfileSummary {
        ProfileSummary(handle: handle, displayName: displayName)
    }

    /// Whether its page offers Report (#94): to a signed-in Account (`viewerHandle` non-nil), and
    /// never on its own Profile. A visitor with no Account reports from the web page instead.
    func offersReport(toViewerWithHandle viewerHandle: String?) -> Bool {
        guard let viewerHandle else { return false }
        return viewerHandle != handle
    }
}

/// A Profile as anyone sees it: the Profile itself, and every List its Account owns or holds an
/// edit grant on that is currently Public, newest first.
struct PublicProfile: Equatable, Sendable {
    let profile: Profile
    let lists: [ProfileList]
}

/// One List on a Profile: what its card shows, and the Share Link it opens through.
struct ProfileList: Identifiable, Hashable, Sendable {
    let id: ListID
    let shareLink: SharingLink
    let details: ListDetails
    /// Whose List it is, when the Profile's Account holds an edit grant on it; nil for its own.
    let owner: ProfileSummary?
}
