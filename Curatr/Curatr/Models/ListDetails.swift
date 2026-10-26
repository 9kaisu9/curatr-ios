import Foundation

/// A List's identity — Name, description, Visibility, icon, colours — kept a separate concept from its
/// Schema (ADR-0008), since none of these carry the Entry-safety hazards ADR-0002 governs.
/// `SchemaRepository.create` takes one alongside a `SchemaDraft` to bring a brand-new List into
/// existence; `loadListDetails`/`saveListDetails` read and write an existing List's own copy.
struct ListDetails: Hashable, Sendable {
    var name: String
    var description: String = ""
    var visibility: Visibility = .private
    /// Optional — a List needs no icon to be created; unset renders as a plain "+" placeholder
    /// wherever it's shown.
    var icon: ListIcon?
    /// The colour of its card, behind a symbol and around a photo.
    var cardColor: ListColor = .defaultCard
    /// The colour of its text on the card, and of a symbol icon.
    var fontColor: ListColor = .defaultFont
}
