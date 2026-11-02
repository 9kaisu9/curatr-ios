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

/// A List's two colours, as they draw. A List on the default pair, white and black, follows the
/// theme, on any theme and for anyone looking at it; any other pair is its owner's and stays as
/// chosen. A deliberate white and black can't be told from an untouched pair, so it follows too.
struct ListColorPair: Hashable, Sendable {
    let card: ListColor
    let font: ListColor

    var isDefault: Bool { card == .defaultCard && font == .defaultFont }

    var drawnCard: Color { isDefault ? CuratrColor.surface : card.color }
    var drawnFont: Color { isDefault ? CuratrColor.text : font.color }

    /// The status bar's colour over the card, running up behind it.
    var statusBar: StatusBarColor { isDefault ? .ground : .over(luminance: card.luminance) }
}
