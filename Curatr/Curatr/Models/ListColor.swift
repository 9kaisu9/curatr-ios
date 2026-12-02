import SwiftUI
import UIKit

/// A colour a List's card or its text takes (CONTEXT.md's List entry): any colour its owner picks,
/// held as "#RRGGBB". The presets are offered first — white and black, then eight hues 45° apart
/// at one saturation and brightness — and their names are how Lists saved before free colours
/// stored them.
struct ListColor: Hashable, Sendable {
    /// "#" and six uppercase hex digits, always.
    let hex: String

    /// Reads "#RRGGBB" or "RRGGBB" in any case, ignoring surrounding spaces; anything else is `nil`.
    init?(hex: String) {
        var digits = hex.trimmingCharacters(in: .whitespaces).uppercased()
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        self.hex = "#" + digits
    }

    /// A preset by its stored name ("orange"), as Lists saved before free colours hold it.
    init?(presetName: String) {
        guard let preset = Self.presets.first(where: { $0.name == presetName }) else { return nil }
        self = preset.color
    }

    var color: Color {
        Color(hex: UInt32(hex.dropFirst(), radix: 16) ?? 0)
    }

    /// What VoiceOver says for it: a preset's name, or a free colour's hex.
    var accessibilityName: String {
        Self.presets.first(where: { $0.color == self })?.name.capitalized ?? hex
    }

    static let white = ListColor(hex: "#FFFFFF")!
    static let black = ListColor(hex: "#000000")!
    static let red = ListColor(hex: "#CC5C5C")!
    static let orange = ListColor(hex: "#CCB05C")!
    static let yellow = ListColor(hex: "#94CC5C")!
    static let green = ListColor(hex: "#5CCC78")!
    static let teal = ListColor(hex: "#5CCCCC")!
    static let blue = ListColor(hex: "#5C78CC")!
    static let purple = ListColor(hex: "#945CCC")!
    static let pink = ListColor(hex: "#CC5CB0")!

    static let defaultCard = white
    static let defaultFont = black

    struct Preset: Sendable {
        let name: String
        let color: ListColor
    }

    static let presets: [Preset] = [
        Preset(name: "white", color: .white),
        Preset(name: "black", color: .black),
        Preset(name: "red", color: .red),
        Preset(name: "orange", color: .orange),
        Preset(name: "yellow", color: .yellow),
        Preset(name: "green", color: .green),
        Preset(name: "teal", color: .teal),
        Preset(name: "blue", color: .blue),
        Preset(name: "purple", color: .purple),
        Preset(name: "pink", color: .pink),
    ]
}

/// A List's two colours, as they draw. A colour its owner chose stays as chosen. One still on its
/// default, white for the card and black for the font, has nothing of its own to keep, so it takes
/// Curatr's own surface and text as far as the List stays readable on that surface (#251); a white
/// or black chosen on purpose can't be told from an untouched one, so it does too.
struct ListColorPair: Hashable, Sendable {
    let card: ListColor
    let font: ListColor

    /// Text needs this much contrast to read on a card (WCAG's ratio for large text and icons).
    private static let readableContrast = 3.0

    var cardIsDefault: Bool { card == .defaultCard }
    var fontIsDefault: Bool { font == .defaultFont }

    /// An untouched card follows `theme`, unless its chosen font couldn't be read on that theme's card.
    private func cardFollows(_ theme: CuratrTheme) -> Bool {
        guard cardIsDefault else { return false }
        let contrast = StatusBarColor.contrast(font.luminance, StatusBarColor.luminance(of: theme.surface))
        return fontIsDefault || contrast >= Self.readableContrast
    }

    private var proto: ProtoSet? {
        let scheme = ProtoPalette.shared.scheme
        return scheme == .current || cardIsDefault ? nil : ProtoSet.make(scheme, card: card)
    }

    var drawnCard: Color {
        if let proto { return proto.card.color }
        return protoTodayCard
    }

    private var protoTodayCard: Color {
        inTheme { theme in cardFollows(theme) ? theme.surface : card.color }
    }

    /// An untouched font follows the theme on a card that does. On a chosen card the theme's colour
    /// could vanish, so it's whichever of black or white reads there.
    var drawnFont: Color {
        if let proto { return proto.card.protoInk(preferring: font).color }
        return protoTodayFont
    }

    private var protoTodayFont: Color {
        inTheme { theme in
            guard fontIsDefault else { return font.color }
            if cardFollows(theme) { return theme.text }
            return StatusBarColor.over(luminance: card.luminance) == .white ? ListColor.white.color : ListColor.black.color
        }
    }

    /// The status bar's colour over the card, running up behind it, in `theme`.
    func statusBar(in theme: CuratrTheme) -> StatusBarColor {
        if let proto { return .over(luminance: proto.ground.luminance) }
        return cardFollows(theme) ? .ground : .over(luminance: card.luminance)
    }

    /// The ground of the List's own screen and its Entries', and the text on it: the card colour
    /// with the font colour on it. An untouched card leaves Curatr's ground as it is, with a chosen
    /// font on it.
    var page: CuratrPage {
        let set = ProtoSet.make(ProtoPalette.shared.scheme, card: card)
        var page = protoTodayPage
        if let proto {
            page = CuratrPage(background: proto.ground.color, ink: proto.ground.protoInk(preferring: font), statusBar: .over(luminance: proto.ground.luminance))
            page.outlinesText = false
        }
        page.tint = set.tint
        page.accent = set.accent
        return page
    }

    private var protoTodayPage: CuratrPage {
        let theme = CuratrTheme.neobrutalism
        if cardFollows(theme) {
            return fontIsDefault ? .standard : CuratrPage(background: theme.background, ink: font, statusBar: .ground)
        }
        let ink = fontIsDefault ? (StatusBarColor.over(luminance: card.luminance) == .white ? ListColor.white : .black) : font
        return CuratrPage(background: card.color, ink: ink, statusBar: .over(luminance: card.luminance))
    }

    /// A colour worked out in Curatr's look.
    private func inTheme(_ color: (CuratrTheme) -> Color) -> Color {
        color(.neobrutalism)
    }
}
