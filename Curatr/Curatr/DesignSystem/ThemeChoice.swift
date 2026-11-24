import SwiftUI
import UIKit

/// One of the looks Curatr can draw in, as the theme picker offers it (#251): a free choice of
/// Follow System, Light or Dark, or a paid theme that is one fixed look day and night. Every
/// theme Curatr has is listed in `all`, and nothing else names a specific one, so adding a theme
/// means adding an entry here and its font files, never touching a screen.
struct ThemeChoice: Identifiable, Sendable {
    /// What a device stores. Never changes once shipped, so a theme can be renamed or restyled
    /// safely. The free three keep the spellings the Appearance stored before themes.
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

    /// Where a device keeps the ID of its choice, in `UserDefaults`: where the Appearance was kept
    /// before themes, so an existing device's Light, Dark or Follow System carries over.
    static let storageKey = "appearance"

    /// Every theme, in the order the picker offers them. Neobrutalism alone for now: one look,
    /// light day and night, that the other themes were taken out for while it's tried.
    static let all: [ThemeChoice] = [
        ThemeChoice(id: "system", name: "Neobrutalism", isPaid: false, look: .fixed(.light, .neobrutalism), font: .neobrutalism),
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

    static let followSystemID = "system"

    private static var followSystem: ThemeChoice { withID(followSystemID)! }

    /// The theme an ID draws as: Follow System for one the registry doesn't know.
    static func inUse(_ id: String) -> ThemeChoice {
        withID(id) ?? followSystem
    }

    /// The colours this choice draws in, where the phone is in `scheme`.
    func palette(for scheme: ColorScheme) -> CuratrTheme {
        switch look {
        case .followsSystem(let light, let dark): scheme == .dark ? dark : light
        case .fixed(_, let palette): palette
        }
    }
}

/// The theme in use, as a trait, so a `CuratrColor` resolves to it wherever it's drawn: in SwiftUI,
/// where `curatrThemeChoice` carries it, and in UIKit, which reads the same trait. A `ThemeChoice`
/// ID.
struct CuratrThemeTrait: UITraitDefinition {
    static let defaultValue = ThemeChoice.followSystemID
    static let affectsColorAppearance = true
}

private struct CuratrThemeChoiceKey: EnvironmentKey, UITraitBridgedEnvironmentKey {
    static let defaultValue = ThemeChoice.followSystemID

    static func read(from traitCollection: UITraitCollection) -> String {
        traitCollection[CuratrThemeTrait.self]
    }

    static func write(to mutableTraits: inout UIMutableTraits, value: String) {
        mutableTraits[CuratrThemeTrait.self] = value
    }
}

extension EnvironmentValues {
    /// The ID of the theme a view and everything under it draws in. Set once, at the root
    /// (`ThemeModifier`); a screen never sets or reads it.
    var curatrThemeChoice: String {
        get { self[CuratrThemeChoiceKey.self] }
        set { self[CuratrThemeChoiceKey.self] = newValue }
    }
}

/// The font a theme sets every type role in (`CuratrTextStyle`); icons keep their own. Each font
/// is bundled as a static regular and bold, listed in `project.yml`'s `UIAppFonts`, with its
/// licence beside it in `DesignSystem/Fonts`.
struct ThemeFont: Sendable {
    /// PostScript names, which can differ from the file's name. A wrong one falls back to the
    /// system font silently, so `ThemeFontTests` loads each.
    let regular: String
    let bold: String
    /// The face a title role (`CuratrTextStyle.isTitle`) is set in, at its own size factor; `nil`
    /// sets titles in `bold`.
    var heading: String? = nil
    var headingSizeFactor: CGFloat = 1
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
    /// Square, a 2pt black border, and hard black shadows with no blur (`CuratrElevation` says what
    /// gets one). A press sinks a control into its shadow, which goes while it's down.
    /// Gumroad's corners: 4pt on what's on the page, 8pt on a sheet. Nothing casts a shadow at
    /// rest but a context menu; a pressed control pops out of the page, up and to the left, onto
    /// its shadow, and one with no shadow shrinks.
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
