import Foundation

/// How Voice Entry words a List's Text Fields, per CONTEXT.md's Writing Style entry. Part of the
/// List's identity, not its Schema (ADR-0008), and it never changes a value with a right answer.
/// The raw values are the Postgres `writing_style` enum's and `extract-entry`'s `writing_style`.
enum WritingStyle: String, CaseIterable, Encodable, Hashable, Sendable {
    case justTheFacts = "just_the_facts"
    case writtenUp = "written_up"

    var title: String {
        switch self {
        case .justTheFacts: "Just the facts"
        case .writtenUp: "Written up"
        }
    }
}
