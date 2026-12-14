import SwiftUI

// Curatr's one look, Neobrutalism: its font, its colours and how its controls are drawn. Every
// screen reads these through `CuratrTextStyle`, `CuratrColor` and the shape modifiers, never
// directly.

/// The fonts every type role is set in (`CuratrTextStyle`); icons keep their own. The bundled ones
/// are listed in `project.yml`'s `UIAppFonts`, each with its licence beside it in
/// `DesignSystem/Fonts`.
struct ThemeFont: Sendable {
    /// PostScript names, which can differ from the file's name. A wrong one falls back to the
    /// system font silently, so `ThemeFontTests` loads each.
    let regular: String
    let bold: String
    /// The big headings' face, set with `headingTracking`.
    let heading: String
    let headingTracking: CGFloat
    /// Scales every role's size on the scale to the size it's set at: 1.12 makes Curatr's type louder
    /// without changing the scale's steps (#290).
    let sizeFactor: CGFloat
    /// The licences' file names in the app bundle, without their `.txt`: one for each bundled font.
    let licences: [String]

    /// Three rounded, loud voices (#290), all under the OFL but Futura, which ships with iOS:
    /// - reading text in Varela Round, which has only a Regular;
    /// - names, buttons and chips in Nunito's ExtraBold, the nearest rounded font with a bold
    ///   (a named instance of its variable font);
    /// - the big headings in Futura Bold, set tight like a poster, never in capitals.
    static let neobrutalism = ThemeFont(
        regular: "VarelaRound-Regular", bold: "Nunito-ExtraBold",
        heading: "Futura-Bold", headingTracking: -0.8,
        sizeFactor: 1.12, licences: ["VarelaRound-OFL", "Nunito-OFL"]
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
