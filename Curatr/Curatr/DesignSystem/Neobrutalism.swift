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

/// Neobrutalism's light colours, after neobrutalism.com's light palette: a warm cream page, white cards,
/// black ink and borders, its yellow for the one main action, a blue for what's chosen, and a hot
/// pink for a Rating, cool enough to stand out from the cream where an orange blended in.
extension CuratrTheme {
    static let neobrutalism = CuratrTheme(
        background: Color(hex: 0xFFF7E8),
        surface: .white,
        atRest: .white,
        button: .white,
        onButton: .black,
        buttonBorder: .black,
        cardButton: .white,
        tintedSurface: Color(hex: 0xFFE7A3),
        text: .black,
        secondaryText: Color(hex: 0x6B6355),
        faint: Color(hex: 0xEFE7D6),
        border: .black,
        mainAction: Color(hex: 0xFFDC58),
        onMainAction: .black,
        selected: Color(hex: 0x74B9FF),
        switchedOn: Color(hex: 0xC8C8C8),
        error: Color(hex: 0xE63946),
        onError: .white,
        rating: Color(hex: 0xFF90E8),
        onRating: .black,
        scrim: .black,
        drawing: .neobrutalism
    )

    /// The same look turned over (#289): a black page with near-black cards, white text, light grey
    /// borders (white was too loud), and white buttons, so the yellow stays the main action's. The
    /// brights stay, but what's chosen takes a deeper blue, so white text on it reads.
    static let neobrutalismDark = CuratrTheme(
        background: .black,
        surface: Color(hex: 0x1C1C1C),
        atRest: Color(hex: 0x1C1C1C),
        button: .white,
        onButton: .black,
        buttonBorder: .black,
        cardButton: .black,
        tintedSurface: Color(hex: 0x2E2810),
        text: .white,
        secondaryText: Color(hex: 0xA3A3A3),
        faint: Color(hex: 0x333333),
        border: Color(hex: 0xA0A0A0),
        mainAction: Color(hex: 0xFFDC58),
        onMainAction: .black,
        selected: Color(hex: 0x2F6FB5),
        switchedOn: Color(hex: 0x4A4A4A),
        error: Color(hex: 0xE63946),
        onError: .white,
        rating: Color(hex: 0xFF90E8),
        onRating: .black,
        scrim: .black,
        drawing: .neobrutalismDark
    )

    /// The look's version for `appearance`, its colours fixed rather than resolved where they're drawn.
    static func neobrutalism(for appearance: ColorScheme) -> CuratrTheme {
        appearance == .dark ? .neobrutalismDark : .neobrutalism
    }
}

extension CuratrDrawing {
    /// Light's drawing. Gumroad's corners: 4pt on what's on the page, 8pt on a sheet, and a 2pt border.
    /// Only a context menu casts a shadow, hard and black with no blur (`CuratrElevation`); a
    /// pressed control shrinks a little in place.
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
        menuShadow: CuratrShadow(color: .black, radius: 0, x: 4, y: 4),
        press: CuratrPress(
            scale: 0.96,
            animation: .spring(response: 0.18, dampingFraction: 0.7)
        )
    )

    /// Light's corners and press, with a thinner border (1.5pt, 3pt chosen), and a context menu's
    /// shadow white, as black wouldn't show on the dark page.
    static let neobrutalismDark: CuratrDrawing = {
        var drawing = CuratrDrawing.neobrutalism
        drawing.borderWidth = 1.5
        drawing.selectedBorderWidth = 3
        drawing.menuShadow = CuratrShadow(color: .white, radius: 0, x: 4, y: 4)
        return drawing
    }()

    /// How Curatr draws in `appearance`: its theme's drawing.
    static func neobrutalism(for appearance: ColorScheme) -> CuratrDrawing {
        CuratrTheme.neobrutalism(for: appearance).drawing
    }
}

extension EnvironmentValues {
    /// How Curatr draws where this is read, in the appearance it's drawn in.
    var curatrDrawing: CuratrDrawing { .neobrutalism(for: colorScheme) }
}
