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

    var label: String {
        switch self {
        case .sexualContent: "Sexual content"
        case .violenceOrHate: "Violence or hate"
        case .harassment: "Harassment"
        case .illegal: "Something illegal"
        case .other: "Something else"
        }
    }
}

/// What a Report is about: a whole List, or one Entry in it. An Entry is reported through the List
/// holding it, which is how the backend checks the reporter can see it.
enum ReportSubject: Hashable, Sendable {
    case list(ListID)
    case entry(EntryID, in: ListID)

    var listID: ListID {
        switch self {
        case let .list(listID), let .entry(_, listID): listID
        }
    }

    var entryID: EntryID? {
        switch self {
        case .list: nil
        case let .entry(entryID, _): entryID
        }
    }
}

/// Identifies a Report once sent — what its reporter's email address is left on.
struct ReportID: Hashable, Sendable {
    let rawValue: UUID
}
