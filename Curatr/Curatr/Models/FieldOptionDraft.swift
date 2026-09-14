import Foundation

/// One choice offered by a Single-Select or Multi-Select Field, as held by a `SchemaDraft`
/// while it is being built or edited.
struct FieldOptionDraft: Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var retired: Bool
    /// Whether any Entry currently holds this Option, loaded at open time when editing an
    /// existing Schema. An Option added during the current editing session is always `false`,
    /// which is what lets it delete outright instead of retiring — see CONTEXT.md's Option entry.
    var inUse: Bool

    init(id: UUID = UUID(), name: String = "", retired: Bool = false, inUse: Bool = false) {
        self.id = id
        self.name = name
        self.retired = retired
        self.inUse = inUse
    }
}
