import Foundation

/// A List's identity — Name, description, Visibility, icon — kept a separate concept from its
/// Schema (ADR-0008), since none of these carry the Entry-safety hazards ADR-0002 governs.
/// `SchemaRepository.create` takes one alongside a `SchemaDraft` to bring a brand-new List into
/// existence; `loadListDetails`/`saveListDetails` read and write an existing List's own copy.
struct ListDetails: Equatable, Sendable {
    var name: String
    var description: String = ""
    var visibility: Visibility = .private
    /// Optional — a List needs no icon to be created; unset renders as a plain "+" placeholder
    /// wherever it's shown.
    var icon: ListIcon?
}
