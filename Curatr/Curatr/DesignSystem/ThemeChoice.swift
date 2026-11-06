import SwiftUI

/// One of the looks Curatr can draw in, as the theme picker offers it (#251): a free choice of
/// Follow System, Light or Dark, or a paid theme that is one fixed look day and night. Every
/// theme Curatr has is listed in `all`, and nothing else names a specific one, so adding a theme
/// means adding an entry here and its font files, never touching a screen.
struct ThemeChoice: Identifiable, Sendable {
    /// What a device stores. Never changes once shipped, so a theme can be renamed or restyled
    /// safely. The free three keep the spellings `Appearance` stored before themes.
    let id: String
    let name: String
    let isPaid: Bool
    let look: Look
    let font: ThemeFont

    enum Look: Sendable {
        /// Light or dark as the phone is, in these colours.
        case followsSystem(light: CuratrTheme, dark: CuratrTheme)
        /// One look whatever the phone is, which also decides whether system-drawn parts are
        /// light or dark.
        case fixed(ColorScheme, CuratrTheme)
    }

    /// What to ask SwiftUI for, so what the system draws (date pickers, the keyboard) matches;
    /// `nil` leaves it to the phone.
    var colorScheme: ColorScheme? {
        switch look {
        case .followsSystem: nil
        case .fixed(let scheme, _): scheme
        }
    }

    /// Every set of colours this choice can draw in: Follow System's two, or a theme's one.
    var palettes: [CuratrTheme] {
        switch look {
        case .followsSystem(let light, let dark): [light, dark]
        case .fixed(_, let palette): [palette]
        }
    }

    /// Where a device keeps the ID of its choice, in `UserDefaults`: where `Appearance` kept its
    /// choice, so an existing device's Light, Dark or Follow System carries over.
    static let storageKey = Appearance.storageKey

    /// Every theme, in the order the picker offers them.
    static let all: [ThemeChoice] = [
        ThemeChoice(id: "system", name: "Follow System", isPaid: false, look: .followsSystem(light: .light, dark: .dark), font: .muli),
        ThemeChoice(id: "light", name: "Light", isPaid: false, look: .fixed(.light, .light), font: .muli),
        ThemeChoice(id: "dark", name: "Dark", isPaid: false, look: .fixed(.dark, .dark), font: .muli),
        ThemeChoice(
            id: "brutalist", name: "Brutalist", isPaid: true, look: .fixed(.light, .brutalist),
            font: ThemeFont(regular: "SpaceMono-Regular", bold: "SpaceMono-Bold", sizeFactor: 0.92, licence: "SpaceMono-OFL")
        ),
        ThemeChoice(
            id: "flat", name: "Flat", isPaid: true, look: .fixed(.dark, .flat),
            font: ThemeFont(regular: "Poppins-Regular", bold: "Poppins-Bold", sizeFactor: 0.94, licence: "Poppins-OFL")
        ),
        // Its PostScript names aren't its file names, which is what `UIFont(name:)` needs.
        ThemeChoice(
            id: "smooth", name: "Smooth", isPaid: true, look: .fixed(.light, .smooth),
            font: ThemeFont(regular: "RoundedMplus1c-Regular", bold: "RoundedMplus1c-Bold", sizeFactor: 1, licence: "MPLUSRounded1c-OFL")
        ),
    ]

    static func withID(_ id: String) -> ThemeChoice? {
        all.first { $0.id == id }
    }

    /// Where a device keeps the ID of the last free choice made, which draws whenever the stored
    /// choice is a paid theme the signed-in Account can't draw. Whatever stores a paid choice has to
    /// set this to the free choice it replaces first: a device from before themes has only ever
    /// stored a free choice under `storageKey`, and without that a lapse would draw Follow System
    /// rather than, say, its Dark.
    static let lastFreeStorageKey = "lastFreeTheme"

    /// The theme that draws. `stored` is the device's choice; a paid one draws only while the
    /// signed-in Account `hasCuratrPro`, and stays stored for when it does again. Otherwise, as for an
    /// ID no longer registered, the last free choice draws, and Follow System if there's none.
    static func drawn(stored: String?, lastFree: String?, hasCuratrPro: Bool) -> ThemeChoice {
        let fallback = lastFree.flatMap(withID).flatMap { $0.isPaid ? nil : $0 } ?? followSystem
        guard let choice = stored.flatMap(withID) else { return fallback }
        return choice.isPaid && !hasCuratrPro ? fallback : choice
    }

    private static var followSystem: ThemeChoice { withID("system")! }
}

/// The font a theme sets every type role in (`CuratrTextStyle`); icons keep their own. Each font
/// is bundled as a static regular and bold, listed in `project.yml`'s `UIAppFonts`, with its
/// licence beside it in `DesignSystem/Fonts`.
struct ThemeFont: Sendable {
    /// PostScript names, which can differ from the file's name. A wrong one falls back to the
    /// system font silently, so `ThemeFontTests` loads each.
    let regular: String
    let bold: String
    /// Scales every role's size, so a font that runs large reads about as big as Muli does.
    let sizeFactor: CGFloat
    /// The licence's file name in the app bundle, without its `.txt`.
    let licence: String

    static let muli = ThemeFont(regular: "Muli-Regular", bold: "Muli-Bold", sizeFactor: 1, licence: "Muli-OFL")
}

/// The paid themes' colours, as chosen from the prototype (#251). Light's and Dark's stay in
/// `Theme.swift`.
extension CuratrTheme {
    static let brutalist = CuratrTheme(
        background: Color(hex: 0xFFE14D),
        surface: .white,
        tintedSurface: Color(hex: 0xFFF0A0),
        text: .black,
        secondaryText: Color(hex: 0x333333),
        faint: .black,
        border: .black,
        mainAction: .black,
        onMainAction: .white,
        selected: Color(hex: 0xFF7AA8),
        error: Color(hex: 0xD40000),
        onError: .white,
        rating: Color(hex: 0x00D1B2),
        onRating: .black,
        scrim: .black
    )

    static let flat = CuratrTheme(
        background: Color(hex: 0x10141C),
        surface: Color(hex: 0x1C222E),
        tintedSurface: Color(hex: 0x2A3242),
        text: Color(hex: 0xF1F4F9),
        secondaryText: Color(hex: 0x9AA5B8),
        faint: Color(hex: 0x323B4C),
        border: Color(hex: 0x323B4C),
        mainAction: Color(hex: 0x5B8CFF),
        onMainAction: Color(hex: 0x0B0F17),
        selected: Color(hex: 0x2C4478),
        error: Color(hex: 0xF87171),
        onError: Color(hex: 0x10141C),
        rating: Color(hex: 0xFBBF24),
        onRating: Color(hex: 0x10141C),
        scrim: .black
    )

    static let smooth = CuratrTheme(
        background: Color(hex: 0xF6F1F8),
        surface: .white,
        tintedSurface: Color(hex: 0xEFE8F6),
        text: Color(hex: 0x2B2533),
        secondaryText: Color(hex: 0x776E85),
        faint: Color(hex: 0xE5DDEC),
        border: Color(hex: 0xE5DDEC),
        mainAction: Color(hex: 0x7C5CFC),
        onMainAction: .white,
        selected: Color(hex: 0xE0D6FF),
        error: Color(hex: 0xD9385E),
        onError: .white,
        rating: Color(hex: 0xFFB86B),
        onRating: Color(hex: 0x2B2533),
        scrim: .black
    )
}
