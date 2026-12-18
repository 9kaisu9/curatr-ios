import Foundation

/// A blocking problem `EntryDraft.validate(against:)` found. Non-empty means the draft is not
/// savable — by the same two rules that gate a save everywhere else in the domain, never by how a
/// value arrived (typed or Voice Entry).
enum EntryDraftIssue: Equatable, Hashable, Sendable {
    /// The Entry's Name is blank (or all whitespace).
    case blankName
    /// The Schema requires a Rating and none is set.
    case missingRating
    /// The Schema requires a Place and none is set.
    case missingPlace
    /// A Field the Schema marks Required has no value.
    case missingRequiredField(fieldID: FieldDraft.ID)
}

extension EntryDraftIssue {
    /// What's missing, as the form labels it.
    func name(in schema: SchemaDraft) -> String {
        switch self {
        case .blankName: "Name"
        case .missingRating: "Rating"
        case .missingPlace: "Place"
        case let .missingRequiredField(fieldID): schema.field(fieldID)?.displayName ?? "Field"
        }
    }
}
