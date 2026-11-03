import SwiftUI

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

/// A List's two colours, as they draw, the same for anyone looking at it. A colour its owner chose
/// stays as chosen. One still on its default, white for the card and black for the font, has nothing
/// of its own to keep, so it follows the theme as far as the List stays readable; a white or black
/// chosen on purpose can't be told from an untouched one, so it does too.
struct ListColorPair: Hashable, Sendable {
    let card: ListColor
    let font: ListColor

    /// Text needs this much contrast to read on a card (WCAG's ratio for large text and icons).
    private static let readableContrast = 3.0
    /// `CuratrTheme.dark`'s surface. The light theme's is white, which is what a card keeps anyway.
    private static let darkSurfaceLuminance = ListColor(hex: "#1F1F1F")!.luminance

    var cardIsDefault: Bool { card == .defaultCard }
    var fontIsDefault: Bool { font == .defaultFont }

    /// An untouched card follows the theme, unless its chosen font couldn't be read on the dark one.
    private var cardFollowsTheme: Bool {
        guard cardIsDefault else { return false }
        let contrast = (font.luminance + 0.05) / (Self.darkSurfaceLuminance + 0.05)
        return fontIsDefault || contrast >= Self.readableContrast
    }

    var drawnCard: Color { cardFollowsTheme ? CuratrColor.surface : card.color }

    /// An untouched font follows the theme on a card that does. On a chosen card the theme's colour
    /// could vanish, so it's whichever of black or white reads there.
    var drawnFont: Color {
        guard fontIsDefault else { return font.color }
        if cardFollowsTheme { return CuratrColor.text }
        return StatusBarColor.over(luminance: card.luminance) == .white ? ListColor.white.color : ListColor.black.color
    }

    /// The status bar's colour over the card, running up behind it.
    var statusBar: StatusBarColor { cardFollowsTheme ? .ground : .over(luminance: card.luminance) }
}
