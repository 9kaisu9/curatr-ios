import SwiftUI

// Design tokens ported from prototypes/schema-builder's Theme.swift (final commit 0b2a1fc),
// which itself mirrors the shipped app's constants/styleGuide.ts. Curatr's one visual language —
// every screen builds on these tokens rather than inventing its own.

enum CuratrColor {
    static let background = Color(hex: 0xF5F3ED)
    static let primary = Color(hex: 0xEFE9DE)
    static let primaryActive = Color(hex: 0xDCD0B9)
    static let white = Color.white
    static let black = Color.black
    static let gray = Color(hex: 0x666666)
    static let lightGray = Color(hex: 0xD9D9D9)
    static let border = Color.black
    static let error = Color(hex: 0xDC2626)
    static let rating = Color(hex: 0xF7B15B)
    /// The Favorite mark (#192). Its own token though it shares `error`'s red for now: the mark
    /// isn't a warning, and #191 may well recolour it.
    static let favorite = Color(hex: 0xDC2626)
}

enum CuratrRadius {
    static let full: CGFloat = 50
    static let large: CGFloat = 25
    static let medium: CGFloat = 21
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
    /// floating control bar (e.g. `CreateListFlowView`'s page dots + Back/Next), which overlays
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

/// A white, bordered, 25pt-radius card — Curatr's one container shape. Border defaults to
/// `CuratrColor.border`; pass a different color for a section that needs its own accent (e.g.
/// Rating's amber border, distinguishing it from a Field card).
struct CuratrCard<Content: View>: View {
    var borderColor: Color = CuratrColor.border
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(CuratrSpacing.cardPadding)
            .background(CuratrColor.white)
            .overlay(
                RoundedRectangle(cornerRadius: CuratrRadius.large)
                    .stroke(borderColor, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
    }
}

/// The black-bordered capsule outline every pill/chip in the app shares — a Field-Type pill, an
/// Option's chip, a bound's number field, and the Rating on/off toggle all clip to this shape.
extension View {
    func curatrPillShape() -> some View {
        overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Capsule())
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
    /// When true, the pill is as tall as a `CuratrIconButton`, to sit beside one in a nav bar —
    /// where, as the system bar's buttons did, it dims while disabled.
    var compact: Bool = false
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .curatrText(.button, color: filled ? CuratrColor.white : CuratrColor.black)
                .lineLimit(1)
                .padding(.horizontal, compact ? CuratrSpacing.medium : CuratrSpacing.large)
                .frame(maxWidth: fillWidth ? .infinity : nil)
                .frame(minHeight: compact ? CuratrIconCircle.diameter : 44)
                .background(filled ? CuratrColor.black : CuratrColor.white)
                .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Capsule())
                .opacity(compact && !isEnabled ? 0.4 : 1)
        }
        .buttonStyle(CuratrButtonStyle())
    }
}

/// A full-screen sheet's standard header: a centered title with a circular "×" close button on
/// the right, balanced by an invisible 40×40 spacer on the left, with a 1px divider below —
/// Curatr's one modal-header shape, shared by every full-screen sheet rather than each one
/// reinventing it. `closeButtonBackground` defaults to the neutral tone most sheets use;
/// the create/edit-List wizard passes its own pill-button tone to match the rest of that flow.
struct CuratrModalHeader: View {
    let title: String
    let onClose: () -> Void
    var closeButtonBackground: Color = CuratrColor.lightGray

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Color.clear.frame(width: CuratrIconCircle.diameter, height: CuratrIconCircle.diameter)
                Spacer()
                Text(title)
                    .curatrText(.modalTitle)
                Spacer()
                closeButton
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.top, CuratrSpacing.large)
            .padding(.bottom, CuratrSpacing.medium)
            Rectangle()
                .fill(CuratrColor.border)
                .frame(height: 1)
        }
    }

    private var closeButton: some View {
        CuratrIconButton(systemImage: "xmark", accessibilityLabel: "Close", background: closeButtonBackground, action: onClose)
    }
}

/// Curatr's pill text field: 50pt tall, fully rounded, white, black border.
struct CuratrTextField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            // `.curatrText` states the text color rather than inheriting it: this field fixes its
            // own background, so leaving the text it sits on to an ambient default is what let the
            // two disagree.
            .curatrText(.body)
            .tint(CuratrColor.black)
            .curatrFieldPill()
    }
}

extension View {
    /// The pill every text input sits in: 50pt tall, white, black-bordered — `CuratrTextField`'s
    /// and `CuratrSearchField`'s alike.
    func curatrFieldPill() -> some View {
        padding(.horizontal, CuratrSpacing.medium)
            .frame(minHeight: 50)
            .background(CuratrColor.white)
            .curatrPillShape()
    }
}
