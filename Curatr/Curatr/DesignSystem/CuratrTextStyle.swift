import SwiftUI

/// Curatr's type scale (#110): every piece of text in the app is one of these roles, each a size +
/// weight + default color, set in Curatr's font (`ThemeFont`), that scales with Dynamic Type via the system text style it sits
/// nearest. Views set text with `.curatrText(_:)` rather than picking a size, so "a section title"
/// or "a row title" looks like itself on every screen. The Share Link pages
/// (`worker/src/render.ts`) mirror the same hierarchy.
///
/// | Role           | Size         | Used for                                                      |
/// |----------------|--------------|---------------------------------------------------------------|
/// | `heroTitle`    | 30 bold      | a screen's name set large under its picture: a List            |
/// | `screenTitle`  | 22 bold      | a screen's own name: an Entry, a Profile                       |
/// | `modalTitle`   | 20 bold      | a full-screen sheet's header                                  |
/// | `sectionTitle` | 18 bold      | a heading over a group of controls or cards                   |
/// | `rowTitle`     | 16 bold      | the name of a row or card, a Field's name, a form's label     |
/// | `button`       | 16 bold      | a pill button's title                                         |
/// | `body`         | 16           | a Field's value, typed input, reading text                     |
/// | `control`      | 14 bold      | a chip, toggle or inline text button's label                   |
/// | `secondary`    | 14 grey      | explanations and supporting text under a title                 |
/// | `caption`      | 12 grey      | counts, timestamps, fine print                                 |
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

    var bold: Bool {
        switch self {
        case .heroTitle, .screenTitle, .modalTitle, .sectionTitle, .rowTitle, .button, .control: true
        case .body, .secondary, .caption: false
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

    /// The role's size in Curatr's font, which runs a little smaller where the font itself runs
    /// large.
    var fontSize: CGFloat {
        size * ThemeFont.neobrutalism.sizeFactor
    }

    var fontName: String {
        bold ? ThemeFont.neobrutalism.bold : ThemeFont.neobrutalism.regular
    }

    /// The role's type, at a fraction of its size for text that has to step down to fit a fixed
    /// space (a photo List card's name and description).
    func font(scale: CGFloat = 1) -> Font {
        .custom(fontName, size: fontSize * scale, relativeTo: relativeTo)
    }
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
        if page.outlinesText {
            content.foregroundStyle(color ?? style.color(on: page)).curatrTextOutline()
        } else {
            content.foregroundStyle(color ?? style.color(on: page))
        }
    }
}

private struct CuratrFontModifier: ViewModifier {
    let style: CuratrTextStyle
    let scale: CGFloat

    func body(content: Content) -> some View {
        content.font(style.font(scale: scale))
    }
}
