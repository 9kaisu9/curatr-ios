import Foundation

/// A blocking problem `SchemaDraft.validate()` found. Non-empty means the draft is not savable.
enum SchemaDraftIssue: Equatable, Sendable {
    /// A Field's name is blank (or all whitespace).
    case blankFieldName(fieldID: FieldDraft.ID)
}
