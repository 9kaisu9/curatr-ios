import SwiftUI

/// Curatr's type scale (#110): every piece of text in the app is one of these roles, each a size +
/// weight + default color, set in the theme's font (`ThemeFont`; titles in its heading face, if it has one), that scales with Dynamic Type via the system text style it sits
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
    var color: Color {
        switch self {
        case .secondary, .caption: CuratrColor.secondaryText
        default: CuratrColor.text
        }
    }

    /// A screen's, a sheet's or a section's title, which a theme with a heading face
    /// (`ThemeFont.heading`) sets in it.
    var isTitle: Bool {
        switch self {
        case .heroTitle, .screenTitle, .modalTitle, .sectionTitle: true
        default: false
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

    /// The role's size in `theme`'s font, which runs a little smaller where the font itself runs
    /// large.
    func size(in theme: ThemeChoice) -> CGFloat {
        size * (heading(in: theme) == nil ? theme.font.sizeFactor : theme.font.headingSizeFactor)
    }

    func fontName(in theme: ThemeChoice) -> String {
        heading(in: theme) ?? (bold ? theme.font.bold : theme.font.regular)
    }

    /// The heading face this role is set in, if it's a title and the theme has one.
    private func heading(in theme: ThemeChoice) -> String? {
        isTitle ? theme.font.heading : nil
    }

    /// The role's type in `theme`'s font, at a fraction of its size for text that has to step down
    /// to fit a fixed space (a photo List card's name and description).
    func font(in theme: ThemeChoice, scale: CGFloat = 1) -> Font {
        .custom(fontName(in: theme), size: size(in: theme) * scale, relativeTo: relativeTo)
    }
}

extension View {
    /// Sets this text in one of Curatr's type roles. `color` overrides the role's default for a
    /// context that needs its own (white on black, red for destructive). `scale` shrinks it, only
    /// where a fixed space leaves no other way to fit.
    func curatrText(_ style: CuratrTextStyle, color: Color? = nil, scale: CGFloat = 1) -> some View {
        curatrFont(style, scale: scale)
            .foregroundStyle(color ?? style.color)
    }

    /// A role's type without its color, for a label whose color belongs to its control — a
    /// toolbar button's tint, which dims itself when the button is disabled.
    func curatrFont(_ style: CuratrTextStyle, scale: CGFloat = 1) -> some View {
        modifier(CuratrFontModifier(style: style, scale: scale))
    }
}

/// Sets a role's type in the font of the theme in use, so text follows a change of theme at once.
private struct CuratrFontModifier: ViewModifier {
    let style: CuratrTextStyle
    let scale: CGFloat

    @Environment(\.curatrThemeChoice) private var themeChoice

    func body(content: Content) -> some View {
        content.font(style.font(in: ThemeChoice.inUse(themeChoice), scale: scale))
    }
}
