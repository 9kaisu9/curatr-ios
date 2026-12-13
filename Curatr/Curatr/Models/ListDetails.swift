import SwiftUI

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
    /// The colour of its card, which every other colour it draws in follows from (`palette`).
    /// Changed to its second colour, the second colour goes back to automatic.
    var cardColor: ListColor = .defaultCard {
        didSet {
            if ListPalette.second(secondColor, on: cardColor) == nil { secondColor = nil }
        }
    }
    /// A font colour it may have been given. Nothing draws it any more (ADR-0018): it's only kept,
    /// so saving the List doesn't lose it.
    var fontColor: ListColor = .defaultFont
    /// The second colour its owner chose for its icon, label areas and chips, one of
    /// `ListPalette.secondColors(for:)`; nil for automatic.
    var secondColor: ListColor?

    /// Every colour it draws in, in `appearance`, which changes only a List left on the default card.
    func palette(in appearance: ColorScheme) -> ListPalette {
        ListPalette(card: cardColor, second: secondColor, in: appearance)
    }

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
