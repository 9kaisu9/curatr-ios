import Foundation

/// An Account's edits to its own Profile, as the Profile screen holds them while they're made:
/// the text as typed, checked against the limits the backend enforces too — counted as it counts
/// them (`char_length`), in Unicode scalars rather than the characters a person sees, so an emoji
/// with a skin tone counts as two.
struct ProfileEdit: Equatable, Sendable {
    static let displayNameLimit = 50
    static let bioLimit = 160

    var displayName: String
    var bio: String
    var picture: PhotoID?

    init(profile: Profile) {
        displayName = profile.displayName ?? ""
        bio = profile.bio ?? ""
        picture = profile.picture
    }

    /// What's saved: trimmed, and nil when nothing's left — a Profile goes by its Handle then.
    var savedDisplayName: String? {
        Self.saved(displayName)
    }

    /// What's saved: trimmed, and nil when nothing's left.
    var savedBio: String? {
        Self.saved(bio)
    }

    /// How many more characters the bio has room for; negative once it's over.
    var bioCharactersRemaining: Int {
        Self.bioLimit - (savedBio?.unicodeScalars.count ?? 0)
    }

    var issues: [ProfileEditIssue] {
        var issues: [ProfileEditIssue] = []
        if (savedDisplayName?.unicodeScalars.count ?? 0) > Self.displayNameLimit { issues.append(.displayNameTooLong) }
        if bioCharactersRemaining < 0 { issues.append(.bioTooLong) }
        return issues
    }

    /// Whether saving would change anything — whitespace a save would trim away doesn't.
    func hasChanges(from profile: Profile) -> Bool {
        savedDisplayName != profile.displayName || savedBio != profile.bio || picture != profile.picture
    }

    private static func saved(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

enum ProfileEditIssue: Equatable, Sendable {
    case displayNameTooLong
    case bioTooLong
}
