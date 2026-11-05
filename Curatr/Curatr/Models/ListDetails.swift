import Foundation

/// A List's identity — Name, description, Visibility, Writing Style, icon, colours — kept a separate concept from its
/// Schema (ADR-0008), since none of these carry the Entry-safety hazards ADR-0002 governs.
/// `SchemaRepository.create` takes one alongside a `SchemaDraft` to bring a brand-new List into
/// existence; `loadListDetails`/`saveListDetails` read and write an existing List's own copy.
struct ListDetails: Hashable, Sendable {
    var name: String
    var description: String = ""
    var visibility: Visibility = .private
    var writingStyle: WritingStyle = .justTheFacts
    /// Optional — a List needs no icon to be created; unset renders as a plain "+" placeholder
    /// wherever it's shown.
    var icon: ListIcon?
    /// The colour of its card, behind a symbol and around a photo.
    var cardColor: ListColor = .defaultCard
    /// The colour of its text on the card, and of a symbol icon.
    var fontColor: ListColor = .defaultFont

    /// Its two colours, as they draw.
    var colorPair: ListColorPair { ListColorPair(card: cardColor, font: fontColor) }

    /// The most a Name may hold, counted as the backend counts it (`char_length`): in Unicode
    /// scalars rather than the characters a person sees, so an emoji with a skin tone counts as two.
    static let nameLimit = 40

    /// `name` cut back to `nameLimit`, a whole character at a time so nothing is left half-cut.
    static func capped(name: String) -> String {
        var name = name
        while name.unicodeScalars.count > nameLimit { name.removeLast() }
        return name
    }
}
