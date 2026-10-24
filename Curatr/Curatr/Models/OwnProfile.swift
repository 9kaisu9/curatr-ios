import Foundation

/// The signed-in Account's own Profile, as only it sees it (#193): the Profile itself, plus what its
/// editor needs and nobody else may know.
struct OwnProfile: Equatable, Sendable {
    var profile: Profile
    /// The name sign-in gave, never shown to anyone else: the editor offers it as a one-tap fill
    /// for the display name, which starts empty.
    var signedInName: String?
    /// Whether the Profile is public, which it is only while the Account owns a Public List.
    var isPublic: Bool
    /// When the Handle may next change; nil while it may now. Only ever set while public.
    var renamableFrom: Date?
    /// Whether the first-Public Handle prompt has been shown, or a Handle picked some other way.
    var handlePrompted: Bool
}

/// One own Profile at a time, so it can drive a sheet.
extension OwnProfile: Identifiable {
    var id: String { profile.handle }
}

/// A Handle as the Account types it, checked before it's sent: its shape only. Whether it's taken
/// or reserved is the backend's to say (CONTEXT.md, Handle).
enum HandleChoice {
    static let lengths = 3...20

    /// What's sent: trimmed and lowercased, as the backend keeps it.
    static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func issue(with text: String) -> HandleIssue? {
        let handle = normalized(text)
        if handle.unicodeScalars.contains(where: { !allowed.contains($0) }) { return .invalidCharacters }
        if handle.count < lengths.lowerBound { return .tooShort }
        if handle.count > lengths.upperBound { return .tooLong }
        return nil
    }

    private static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789_")
}

enum HandleIssue: Equatable, Sendable {
    case tooShort
    case tooLong
    case invalidCharacters

    var message: String {
        switch self {
        case .tooShort: "At least \(HandleChoice.lengths.lowerBound) characters."
        case .tooLong: "At most \(HandleChoice.lengths.upperBound) characters."
        case .invalidCharacters: "Only letters, digits and _."
        }
    }
}
