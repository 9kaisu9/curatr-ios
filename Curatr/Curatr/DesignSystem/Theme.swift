import SwiftUI
import UIKit

// Design tokens ported from prototypes/schema-builder's Theme.swift (final commit 0b2a1fc),
// which itself mirrors the shipped app's constants/styleGuide.ts. Curatr's one visual language —
// every screen builds on these tokens rather than inventing its own.

/// Curatr's look: a colour for each job a colour does (ADR-0013), and how its controls are drawn
/// (`CuratrDrawing`). There's one look, Neobrutalism, in a light and a dark version
/// (`neobrutalism(for:)`). A List's own colours aren't part of it (`ListPalette`), except that one
/// left on its default has Curatr's page and, in dark, Curatr's dark card.
struct CuratrTheme {
    /// Behind everything on a screen.
    let background: Color
    /// A card or a field, sitting on the background.
    let surface: Color
    /// A control you fill in or pick from at rest: a field, a chip, an option. Its own role, apart
    /// from `surface`, though they're the same colour in both appearances.
    let atRest: Color
    /// A button on the page that isn't the main action: an icon button, a secondary pill, a small ×.
    /// White in both appearances, so in dark it stands off the page and apart from the fields.
    let button: Color
    /// Text and icons on `button`.
    let onButton: Color
    /// The border of a button filled in a colour of its own: `button`'s white, the main action's
    /// yellow. Black in both appearances: grey only helps a dark fill stand off the dark page, and
    /// these stand off it already (#289).
    let buttonBorder: Color
    /// A plain button on a dialog's or action sheet's card, which sits on the card rather than the
    /// page: white in light, the page's black in dark. Its text is `text`.
    let cardButton: Color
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
    /// An icon button whose setting is on: sort and filter while one is in force. A neutral grey,
    /// since it sits on a List's own colours, which a blue would clash with.
    let switchedOn: Color
    let error: Color
    /// Text on a filled destructive action, whose fill is `error`.
    let onError: Color
    let rating: Color
    let onRating: Color
    /// The dim behind a dialog, which darkens whatever the look.
    let scrim: Color
    let drawing: CuratrDrawing
}

/// The colours every screen draws with, each Neobrutalism's colour for its role, resolved light or dark
/// where it's drawn: so a part of a screen that stays light in dark mode (a List's and an Entry's
/// content, `curatrLightContent()`) draws in light's colours. The fade over a hero photo, the photo
/// viewer's black and what's on it stay literal `Color`s.
enum CuratrColor {
    static let background = role(\.background)
    static let surface = role(\.surface)
    static let atRest = role(\.atRest)
    static let button = role(\.button)
    static let onButton = role(\.onButton)
    static let buttonBorder = role(\.buttonBorder)
    static let cardButton = role(\.cardButton)
    static let tintedSurface = role(\.tintedSurface)
    static let text = role(\.text)
    static let secondaryText = role(\.secondaryText)
    static let faint = role(\.faint)
    static let border = role(\.border)
    static let mainAction = role(\.mainAction)
    static let onMainAction = role(\.onMainAction)
    static let selected = role(\.selected)
    static let switchedOn = role(\.switchedOn)
    static let error = role(\.error)
    static let onError = role(\.onError)
    static let rating = role(\.rating)
    static let onRating = role(\.onRating)
    static let scrim = role(\.scrim)

    private static func role(_ color: KeyPath<CuratrTheme, Color>) -> Color {
        let light = UIColor(CuratrTheme.neobrutalism[keyPath: color])
        let dark = UIColor(CuratrTheme.neobrutalismDark[keyPath: color])
        return Color(UIColor { $0.userInterfaceStyle == .dark ? dark : light })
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
/// only holds things, so it's flat (`CuratrElevation`). Border defaults to `CuratrColor.border`; pass a different color for a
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
/// `Button` component's two variants: `filled` (the main action's yellow, for the one emphasized
/// action on a screen) or outline (`button`: white with black text, in both appearances). Every tap gives the shared haptic-and-scale feedback via `CuratrButtonStyle`.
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
                .curatrText(.button, color: filled ? CuratrColor.onMainAction : CuratrColor.onButton)
                .lineLimit(1)
                .padding(.horizontal, compact ? CuratrSpacing.medium : CuratrSpacing.large)
                .frame(maxWidth: fillWidth ? .infinity : nil)
                .frame(minHeight: compact ? CuratrIconFace.size : 44)
                .curatrShape(
                    .pill,
                    fill: filled ? CuratrColor.mainAction : CuratrColor.button,
                    border: CuratrColor.buttonBorder,
                    elevation: .pressable
                )
                // Disabled reads as disabled in both appearances, whatever the border.
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(CuratrButtonStyle())
    }
}

/// A full-screen sheet's standard header: a centered title with a circular "×" close button on
/// the right, balanced by an invisible spacer of the button's size on the left, with no divider below until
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
///
/// `wraps` lets a long value run onto more lines, the field growing to show all of it, rather than
/// scrolling sideways within one: for what an Entry holds, its Name and a Text Field's value. The
/// value itself stays one line: Return finishes typing rather than starting a new line, and a line
/// break pasted in becomes a space (`singleLine`).
struct CuratrTextField: View {
    let placeholder: String
    @Binding var text: String
    var wraps = false

    @FocusState private var isFocused: Bool

    var body: some View {
        field
            // `.curatrText` states the text color rather than inheriting it: this field fixes its
            // own background, so leaving the text it sits on to an ambient default is what let the
            // two disagree.
            .curatrText(.body)
            .tint(CuratrColor.text)
            // Room above and below a wrapped value's first and last lines.
            .padding(.vertical, wraps ? CuratrSpacing.medium : 0)
            .curatrFieldPill()
    }

    @ViewBuilder
    private var field: some View {
        if wraps {
            TextField(placeholder, text: wrappedText, axis: .vertical)
                .focused($isFocused)
                .submitLabel(.done)
        } else {
            TextField(placeholder, text: $text)
        }
    }

    private var wrappedText: Binding<String> {
        Binding(
            get: { text },
            set: { newValue in
                // A vertical field takes Return as a new line: here it finishes typing instead.
                if newValue.last?.isNewline == true { isFocused = false }
                text = Self.singleLine(newValue)
            }
        )
    }

    /// `text` on one line: each run of line breaks a space, or nothing at either end.
    static func singleLine(_ text: String) -> String {
        guard text.contains(where: \.isNewline) else { return text }
        return text.split(whereSeparator: \.isNewline).joined(separator: " ")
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

    /// A field for a few lines of text (a List's description, a bio): the same shape and colour
    /// as `curatrFieldPill`, so it reads as somewhere to type rather than a card.
    func curatrTextArea() -> some View {
        tint(CuratrColor.text)
            .padding(CuratrSpacing.cardPadding)
            .curatrShape(.field, fill: CuratrColor.atRest, elevation: .pressable)
    }
}
