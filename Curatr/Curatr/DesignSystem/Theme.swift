import SwiftUI
import UIKit

// Design tokens ported from prototypes/schema-builder's Theme.swift (final commit 0b2a1fc),
// which itself mirrors the shipped app's constants/styleGuide.ts. Curatr's one visual language —
// every screen builds on these tokens rather than inventing its own.

/// One look for Curatr: a colour for each job a colour does (ADR-0013), and how its controls are
/// drawn (`CuratrDrawing`). Adding a look means adding a value here, not touching a screen. A List's
/// own colours aren't part of it, except one still on its default (`ListColorPair`).
struct CuratrTheme {
    /// Behind everything on a screen.
    let background: Color
    /// A card or a field, sitting on the background.
    let surface: Color
    /// A control at rest. Its own role, since a look without borders would lose a button on a card
    /// of the same colour; today it's `surface`.
    let atRest: Color
    /// A surface that's set apart without being a button: a moderation notice, the current page's dot.
    let tintedSurface: Color
    /// Text and icons, and the cursor and links that go with them.
    let text: Color
    /// Explanations, placeholders and other supporting text and icons.
    let secondaryText: Color
    /// The quietest marks: dividers, the sheet grabber, an empty picture's placeholder.
    let faint: Color
    let border: Color
    /// The one main action on a screen.
    let mainAction: Color
    let onMainAction: Color
    /// A control that's on, or chosen.
    let selected: Color
    let error: Color
    /// Text on a filled destructive action, whose fill is `error`.
    let onError: Color
    let rating: Color
    let onRating: Color
    /// The dim behind a dialog, which darkens whatever the look.
    let scrim: Color
    var drawing: CuratrDrawing

    /// The theme a view is drawn in: `override` when one is set on it, otherwise the colours the
    /// theme in use (`choice`, a `ThemeChoice` ID) has for its appearance.
    static func resolved(
        for colorScheme: ColorScheme,
        choice: String = ThemeChoice.followSystemID,
        override: CuratrTheme?
    ) -> CuratrTheme {
        override ?? ThemeChoice.inUse(choice).palette(for: colorScheme)
    }

    /// The theme in use where a colour is resolved: the one its traits carry (`CuratrThemeTrait`), in
    /// their appearance.
    static func inUse(_ traits: UITraitCollection) -> CuratrTheme {
        let scheme: ColorScheme = traits.userInterfaceStyle == .dark ? .dark : .light
        return ThemeChoice.inUse(traits[CuratrThemeTrait.self]).palette(for: scheme)
    }

    /// This theme's colours, drawn another way.
    func drawn(_ drawing: CuratrDrawing) -> CuratrTheme {
        var theme = self
        theme.drawing = drawing
        return theme
    }

    static let light = CuratrTheme(
        background: Color(hex: 0xF5F3ED),
        surface: .white,
        atRest: .white,
        tintedSurface: Color(hex: 0xEFE9DE),
        text: .black,
        secondaryText: Color(hex: 0x666666),
        faint: Color(hex: 0xD9D9D9),
        border: .black,
        mainAction: .black,
        onMainAction: .white,
        selected: Color(hex: 0xDCD0B9),
        error: Color(hex: 0xDC2626),
        onError: .white,
        rating: Color(hex: 0xF7B15B),
        onRating: .black,
        scrim: .black,
        drawing: .today
    )

    /// Espresso, which replaced #240's Charcoal. The main action is the light fill here, and the amber and what's on it stay
    /// as they are.
    static let dark = CuratrTheme(
        background: Color(hex: 0x1B1814),
        surface: Color(hex: 0x27231D),
        atRest: Color(hex: 0x27231D),
        tintedSurface: Color(hex: 0x2F2A23),
        text: Color(hex: 0xF5F3ED),
        secondaryText: Color(hex: 0xAFA89C),
        faint: Color(hex: 0x4A443A),
        border: Color(hex: 0xF5F3ED),
        mainAction: Color(hex: 0xF5F3ED),
        onMainAction: Color(hex: 0x1B1814),
        selected: Color(hex: 0x5C4F3A),
        error: Color(hex: 0xF87171),
        onError: Color(hex: 0x1B1814),
        rating: Color(hex: 0xF7B15B),
        onRating: .black,
        scrim: .black,
        drawing: .today
    )
}

/// The colours every screen draws with. Each takes its value from the theme in use
/// (`CuratrThemeTrait`) and the appearance it's drawn in, so a screen follows a change of theme
/// without knowing about it. The fade over a
/// hero photo, the photo viewer's black and what's on it, and the debug badge stay literal `Color`s:
/// they look the same whatever the look.
enum CuratrColor {
    static let background = role(\.background)
    static let surface = role(\.surface)
    static let atRest = role(\.atRest)
    static let tintedSurface = role(\.tintedSurface)
    static let text = role(\.text)
    static let secondaryText = role(\.secondaryText)
    static let faint = role(\.faint)
    static let border = role(\.border)
    static let mainAction = role(\.mainAction)
    static let onMainAction = role(\.onMainAction)
    static let selected = role(\.selected)
    static let error = role(\.error)
    static let onError = role(\.onError)
    static let rating = role(\.rating)
    static let onRating = role(\.onRating)
    static let scrim = role(\.scrim)

    private static func role(_ color: KeyPath<CuratrTheme, Color> & Sendable) -> Color {
        Color(uiColor: UIColor { traits in UIColor(CuratrTheme.inUse(traits)[keyPath: color]) })
    }
}

extension DynamicTypeSize {
    /// Two controls side by side, which stack at the accessibility text sizes, where sharing the
    /// width would break their words in half.
    var sideBySideLayout: AnyLayout {
        isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: CuratrSpacing.large))
            : AnyLayout(HStackLayout(alignment: .top, spacing: CuratrSpacing.medium))
    }
}

enum CuratrSpacing {
    static let xs: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    static let large: CGFloat = 16
    static let section: CGFloat = 32
    static let cardPadding: CGFloat = 14
    static let screenHorizontal: CGFloat = 24
    /// Bottom clearance a scrollable page must reserve so its last item never sits behind a
    /// floating control bar (e.g. a shared List preview's Watch button), which overlays
    /// content rather than taking its own layout row. Matches the RN reference's page padding.
    static let floatingControlsClearance: CGFloat = 120
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

/// A white, bordered card — Curatr's one container shape, standing on its own on the page. It
/// only holds things, so it's flat: the controls in it cast the shadows (`CuratrElevation`). Border defaults to `CuratrColor.border`; pass a different color for a
/// section that needs its own accent (e.g. Rating's amber border, distinguishing it from a Field
/// card).
struct CuratrCard<Content: View>: View {
    var borderColor: Color = CuratrColor.border
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(CuratrSpacing.cardPadding)
            .curatrShape(.card, fill: CuratrColor.surface, border: borderColor)
    }
}

/// The bordered pill outline every pill/chip in the app shares — a Field-Type pill, an Option's
/// chip, and the Rating on/off toggle all clip to this shape. Pressable, since nearly every pill is
/// a control; a label in a pill's shape (a Rating) passes `.flat`.
extension View {
    func curatrPillShape(elevation: CuratrElevation = .pressable) -> some View {
        curatrShape(.pill, elevation: elevation)
    }
}

/// Fully-rounded pill button — Curatr's one button shape, mirroring the shipped RN app's
/// `Button` component's two variants: `filled` (RN's "primary" — black fill, white text, for the
/// one emphasized action on a screen) or outline (RN's "secondary" default — white fill, black
/// text). Every tap gives the shared haptic-and-scale feedback via `CuratrButtonStyle`.
struct CuratrPillButton: View {
    let title: String
    var filled: Bool = true
    /// When true, the pill stretches to fill its container's width instead of hugging the
    /// title — for a row of buttons (e.g. Back/Next) that must stay the same size as each
    /// other's label changes, rather than resizing around whichever text is currently longest.
    var fillWidth: Bool = false
    /// When true, the pill is as tall as a `CuratrIconButton`, to sit beside one in a nav bar. Any
    /// pill dims while disabled, so it reads as disabled in a theme with no border or shadow (#251).
    var compact: Bool = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .curatrText(.button, color: filled ? CuratrColor.onMainAction : CuratrColor.text)
                .lineLimit(1)
                .padding(.horizontal, compact ? CuratrSpacing.medium : CuratrSpacing.large)
                .frame(maxWidth: fillWidth ? .infinity : nil)
                .frame(minHeight: compact ? CuratrIconFace.size : 44)
                .curatrShape(.pill, fill: filled ? CuratrColor.mainAction : CuratrColor.atRest, elevation: .pressable)
                // Disabled reads as disabled in every theme, a borderless, shadowless one included.
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(CuratrButtonStyle())
    }
}

/// A full-screen sheet's standard header: a centered title with a circular "×" close button on
/// the right, balanced by an invisible 40×40 spacer on the left, with no divider below until
/// content scrolls under it (`curatrScrollEdgeLine`) — Curatr's one modal-header shape, shared by every full-screen sheet rather than each one
/// reinventing it.
struct CuratrModalHeader: View {
    let title: String
    let onClose: () -> Void

    var body: some View {
        HStack {
            Color.clear.frame(width: CuratrIconFace.size, height: CuratrIconFace.size)
            Spacer()
            Text(title)
                .curatrText(.modalTitle)
            Spacer()
            closeButton
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, CuratrSpacing.large)
        .padding(.bottom, CuratrSpacing.medium)
    }

    private var closeButton: some View {
        CuratrIconButton(systemImage: "xmark", accessibilityLabel: "Close", action: onClose)
    }
}

/// Curatr's text field: 50pt tall, in the field role's shape (`curatrFieldPill`).
struct CuratrTextField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            // `.curatrText` states the text color rather than inheriting it: this field fixes its
            // own background, so leaving the text it sits on to an ambient default is what let the
            // two disagree.
            .curatrText(.body)
            .tint(CuratrColor.text)
            .curatrFieldPill()
    }
}

extension View {
    /// What every input sits in: 50pt tall, in the field role's shape, at rest's colour and raised,
    /// since you tap it — `CuratrTextField`'s, `CuratrSearchField`'s, a number's and a date's alike,
    /// so a theme can't leave one looking unlike the rest.
    func curatrFieldPill() -> some View {
        padding(.horizontal, CuratrSpacing.medium)
            .frame(minHeight: 50)
            .curatrShape(.field, fill: CuratrColor.atRest, elevation: .pressable)
    }

    /// A field for a few lines of text (a List's description, a bio): the same shape, colour and
    /// shadow as `curatrFieldPill`, so it reads as somewhere to type rather than a card.
    func curatrTextArea() -> some View {
        tint(CuratrColor.text)
            .padding(CuratrSpacing.cardPadding)
            .curatrShape(.field, fill: CuratrColor.atRest, elevation: .pressable)
    }
}
