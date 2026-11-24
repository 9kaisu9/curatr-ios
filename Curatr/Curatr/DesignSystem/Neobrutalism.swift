import SwiftUI

// Curatr's one look, Neobrutalism: its font, its colours and how its controls are drawn. Every
// screen reads these through `CuratrTextStyle`, `CuratrColor` and the shape modifiers, never
// directly.

/// The font every type role is set in (`CuratrTextStyle`); icons keep their own. Bundled as a
/// variable font, listed in `project.yml`'s `UIAppFonts`, with its licence beside it in
/// `DesignSystem/Fonts`.
struct ThemeFont: Sendable {
    /// PostScript names, which can differ from the file's name. A wrong one falls back to the
    /// system font silently, so `ThemeFontTests` loads each.
    let regular: String
    let bold: String
    /// Scales every role's size, so a font that runs large reads about as big as the scale's sizes mean.
    let sizeFactor: CGFloat
    /// The licence's file name in the app bundle, without its `.txt`.
    let licence: String

    /// One grotesk for everything, titles in its Bold, after Gumroad's ABC Favorit (paid, so not
    /// bundled): Hanken Grotesk, under the OFL. A variable font, so iOS names its Bold instance after
    /// its default, Regular.
    static let neobrutalism = ThemeFont(
        regular: "HankenGrotesk-Regular", bold: "HankenGrotesk-Regular_Bold",
        sizeFactor: 1, licence: "HankenGrotesk-OFL"
    )
}

/// Neobrutalism's colours, after neobrutalism.com's light palette: a warm cream page, white cards,
/// black ink and borders, its yellow for the one main action, a blue for what's chosen, and a hot
/// pink for a Rating, cool enough to stand out from the cream where an orange blended in.
extension CuratrTheme {
    static let neobrutalism = CuratrTheme(
        background: Color(hex: 0xFFF7E8),
        surface: .white,
        atRest: .white,
        tintedSurface: Color(hex: 0xFFE7A3),
        text: .black,
        secondaryText: Color(hex: 0x6B6355),
        faint: Color(hex: 0xEFE7D6),
        border: .black,
        mainAction: Color(hex: 0xFFDC58),
        onMainAction: .black,
        selected: Color(hex: 0x74B9FF),
        error: Color(hex: 0xE63946),
        onError: .white,
        rating: Color(hex: 0xFF90E8),
        onRating: .black,
        scrim: .black,
        drawing: .neobrutalism
    )
}

extension CuratrDrawing {
    /// Gumroad's corners: 4pt on what's on the page, 8pt on a sheet, and a 2pt black border.
    /// Nothing casts a shadow at rest but a context menu; a pressed control pops out of the page,
    /// up and to the left, onto a hard black shadow with no blur, and one with no shadow
    /// (`CuratrElevation`) shrinks.
    static let neobrutalism = CuratrDrawing(
        card: .radius(4),
        panel: .radius(4),
        pill: .radius(4),
        field: .radius(4),
        iconButton: .radius(4),
        checkbox: .radius(4),
        image: .radius(4),
        indicator: .radius(2),
        sheetRadius: 8,
        borderWidth: 2,
        selectedBorderWidth: 3.5,
        shadow: CuratrShadow(color: .black, radius: 0, x: 4, y: 4),
        floatingShadow: CuratrShadow(color: .black, radius: 0, x: 4, y: 4),
        press: CuratrPress(
            scale: 1,
            offset: CGSize(width: -4, height: -4),
            popsOut: true,
            shrinkScale: 0.96,
            animation: .spring(response: 0.18, dampingFraction: 0.7)
        )
    )
}
