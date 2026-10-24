import Foundation

/// What a Report says is wrong (CONTEXT.md, Report), named as Postgres's `report_category` names
/// it. Copyright isn't one: a claim goes to the designated agent, since a valid one carries things a
/// Report doesn't collect.
enum ReportCategory: String, CaseIterable, Codable, Sendable {
    case sexualContent = "sexual_content"
    case violenceOrHate = "violence_or_hate"
    case harassment
    case illegal
    case other
    /// An intimate image Report's category (OSA s.20A). Never picked on the ordinary form: it has its
    /// own path, with its declarations — see `IntimateImageReportDraft`.
    case intimateImage = "intimate_image"

    /// What the ordinary Report form offers.
    static let pickable: [ReportCategory] = [.sexualContent, .violenceOrHate, .harassment, .illegal, .other]

    var label: String {
        switch self {
        case .sexualContent: "Sexual content"
        case .violenceOrHate: "Violence or hate"
        case .harassment: "Harassment"
        case .illegal: "Something illegal"
        case .other: "Something else"
        case .intimateImage: "An intimate image"
        }
    }
}

/// What a Report is about: a whole List, one Entry in it, or an Account's Profile itself. An Entry
/// is reported through the List holding it, which is how the backend checks the reporter can see
/// it; a Profile is public, so its Handle is all it takes.
enum ReportSubject: Hashable, Sendable {
    case list(ListID)
    case entry(EntryID, in: ListID)
    /// The Profile page's own content — its name, Handle, picture or bio — with no List or Entry
    /// attached (#94).
    case profile(handle: String)

    /// What the form calls it: "Report this …".
    var noun: String {
        switch self {
        case .list: "List"
        case .entry: "Entry"
        case .profile: "Profile"
        }
    }

    /// What the form asks, as the Share Link page's form asks it.
    var prompt: String {
        switch self {
        case .list, .entry:
            "Tell us what's wrong with this \(noun). Whoever made it is never told who reported it, or what was said."
        case .profile:
            "Tell us what's wrong with this Profile — its name, Handle, picture or bio. Its Account is never told who reported it, or what was said."
        }
    }
}

/// Identifies a Report once sent — what its reporter's email address is left on.
struct ReportID: Hashable, Sendable {
    let rawValue: UUID
}
