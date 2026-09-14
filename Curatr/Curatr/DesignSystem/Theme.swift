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
}

extension Font {
    static func muli(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Muli-Bold" : "Muli-Regular", size: size)
    }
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

/// A white, black-bordered, 25pt-radius card — Curatr's one container shape.
struct CuratrCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(CuratrSpacing.cardPadding)
            .background(CuratrColor.white)
            .overlay(
                RoundedRectangle(cornerRadius: CuratrRadius.large)
                    .stroke(CuratrColor.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
    }
}

/// Fully-rounded pill button — Curatr's one button shape, filled or outline.
/// Every tap gives the shared haptic-and-scale feedback via `CuratrButtonStyle`.
struct CuratrPillButton: View {
    let title: String
    var filled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.muli(16, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.large)
                .frame(height: 44)
                .background(filled ? CuratrColor.primary : CuratrColor.white)
                .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Capsule())
        }
        .buttonStyle(CuratrButtonStyle())
    }
}

/// Curatr's pill text field: 50pt tall, fully rounded, white, black border.
struct CuratrTextField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            .font(.muli(14))
            .padding(.horizontal, 12)
            .frame(height: 50)
            .background(CuratrColor.white)
            .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Capsule())
    }
}
