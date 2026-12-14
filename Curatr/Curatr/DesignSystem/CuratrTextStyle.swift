import SwiftUI

/// Curatr's type scale (#110): every piece of text in the app is one of these roles, each a size +
/// weight + default color, set in Curatr's font (`ThemeFont`), that scales with Dynamic Type via the system text style it sits
/// nearest. Views set text with `.curatrText(_:)` rather than picking a size, so "a section title"
/// or "a row title" looks like itself on every screen. The Share Link pages
/// (`worker/src/render.ts`) mirror the same hierarchy in their own font.
///
/// Three voices (#290): the big headings in Futura Bold, set tight; names, buttons and chips in
/// Nunito ExtraBold; reading text in Varela Round. Every size is set 12% bigger than the scale's
/// (`ThemeFont.sizeFactor`), so "Size" is the scale and "Set at" what's drawn.
///
/// | Role           | Size | Set at | Face            | Used for                                                  |
/// |----------------|------|--------|-----------------|-----------------------------------------------------------|
/// | `heroTitle`    | 30   | 33.6   | Futura, tight   | a screen's name set large under its picture: a List        |
/// | `screenTitle`  | 22   | 24.6   | Futura, tight   | a screen's own name: an Entry, a Profile                   |
/// | `modalTitle`   | 20   | 22.4   | Futura, tight   | a full-screen sheet's header                              |
/// | `sectionTitle` | 18   | 20.2   | Futura, tight   | a heading over a group of controls or cards               |
/// | `rowTitle`     | 16   | 17.9   | Nunito          | the name of a row or card, a Field's name, a form's label |
/// | `button`       | 16   | 17.9   | Nunito          | a pill button's title                                     |
/// | `body`         | 16   | 17.9   | Varela Round    | a Field's value, typed input, reading text                 |
/// | `control`      | 14   | 15.7   | Nunito          | a chip, toggle or inline text button's label               |
/// | `secondary`    | 14   | 15.7   | Varela Round    | explanations and supporting text under a title, grey       |
/// | `caption`      | 12   | 13.4   | Varela Round    | counts, timestamps, fine print, grey                       |
enum CuratrTextStyle: CaseIterable {
    case heroTitle
    case screenTitle
    case modalTitle
    case sectionTitle
    case rowTitle
    case button
    case body
    case control
    case secondary
    case caption

    var size: CGFloat {
        switch self {
        case .heroTitle: 30
        case .screenTitle: 22
        case .modalTitle: 20
        case .sectionTitle: 18
        case .rowTitle, .button, .body: 16
        case .control, .secondary: 14
        case .caption: 12
        }
    }

    /// Which of Curatr's three voices the role speaks in (#290).
    var voice: CuratrVoice {
        switch self {
        case .heroTitle, .screenTitle, .modalTitle, .sectionTitle: .heading
        case .rowTitle, .button, .control: .name
        case .body, .secondary, .caption: .reading
        }
    }

    /// The color the role takes unless its context says otherwise (white on a filled button,
    /// red for a destructive action).
    var color: Color { color(on: .standard) }

    /// The role's colour straight on `page`'s ground.
    func color(on page: CuratrPage) -> Color {
        switch self {
        case .secondary, .caption: page.secondaryText
        default: page.text
        }
    }

    /// The system text style whose Dynamic Type scaling this role follows.
    var relativeTo: Font.TextStyle {
        switch self {
        case .heroTitle: .largeTitle
        case .screenTitle: .title2
        case .modalTitle: .title3
        case .sectionTitle: .headline
        case .rowTitle, .button, .body: .body
        case .control, .secondary: .subheadline
        case .caption: .caption
        }
    }

    /// The role's size as set: its size on the scale times the font's `sizeFactor`.
    var fontSize: CGFloat {
        size * ThemeFont.neobrutalism.sizeFactor
    }

    var fontName: String {
        let font = ThemeFont.neobrutalism
        switch voice {
        case .heading: return font.heading
        case .name: return font.bold
        case .reading: return font.regular
        }
    }

    /// Letter spacing: the headings' tight setting, the font's own spacing for everything else.
    var tracking: CGFloat {
        voice == .heading ? ThemeFont.neobrutalism.headingTracking : 0
    }

    /// The role's type, at a fraction of its size for text that has to step down to fit a fixed
    /// space (a photo List card's name and description).
    func font(scale: CGFloat = 1) -> Font {
        .custom(fontName, size: fontSize * scale, relativeTo: relativeTo)
    }
}

/// The three faces Curatr's type speaks in: a screen's, sheet's or section's title in the heading
/// face, set tight; names, buttons and chips in the bold face; reading text in the regular one.
enum CuratrVoice {
    case heading
    case name
    case reading
}

extension View {
    /// Sets this text in one of Curatr's type roles. `color` overrides the role's default for a
    /// context that needs its own (white on black, red for destructive). `scale` shrinks it, only
    /// where a fixed space leaves no other way to fit.
    /// Without one, it takes the role's colour on the screen's ground (`CuratrPage`).
    func curatrText(_ style: CuratrTextStyle, color: Color? = nil, scale: CGFloat = 1) -> some View {
        curatrFont(style, scale: scale)
            .modifier(CuratrTextColorModifier(style: style, color: color))
    }

    /// A role's type without its color, for a label whose color belongs to its control — a
    /// toolbar button's tint, which dims itself when the button is disabled.
    func curatrFont(_ style: CuratrTextStyle, scale: CGFloat = 1) -> some View {
        modifier(CuratrFontModifier(style: style, scale: scale))
    }
}

private struct CuratrTextColorModifier: ViewModifier {
    let style: CuratrTextStyle
    let color: Color?

    @Environment(\.curatrPage) private var page

    func body(content: Content) -> some View {
        content.foregroundStyle(color ?? style.color(on: page))
    }
}

private struct CuratrFontModifier: ViewModifier {
    let style: CuratrTextStyle
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .font(style.font(scale: scale))
            .tracking(style.tracking)
    }
}
