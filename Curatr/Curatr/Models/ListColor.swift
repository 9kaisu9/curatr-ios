import SwiftUI

/// The colour a List's card takes (CONTEXT.md's List entry): one of the presets its owner picks from,
/// or any "#RRGGBB" a List was given while those could be typed. Every other colour a List draws in
/// is worked out from it (`ListPalette`).
struct ListColor: Sendable {
    /// "#" and six uppercase hex digits, always.
    let hex: String
    /// As the List stores it: a hex in the case it was saved in, or an old preset's name. Written back as it was
    /// read, so editing a List leaves a colour nobody touched alone.
    let stored: String

    /// Reads "#RRGGBB" or "RRGGBB" in any case, ignoring surrounding spaces; anything else is `nil`.
    init?(hex: String) {
        guard let hex = Self.normalized(hex) else { return nil }
        self.init(hex: hex, stored: hex)
    }

    /// A colour as a List holds it: a hex, or the name of a preset as it was when names were stored
    /// ("orange"). Anything else is `nil`.
    init?(stored: String) {
        if let hex = Self.normalized(stored) {
            self.init(hex: hex, stored: stored)
        } else if let hex = Self.oldPresets.first(where: { $0.name == stored })?.hex {
            self.init(hex: hex, stored: stored)
        } else {
            return nil
        }
    }

    private init(hex: String, stored: String) {
        self.hex = hex
        self.stored = stored
    }

    private static func normalized(_ hex: String) -> String? {
        var digits = hex.trimmingCharacters(in: .whitespaces).uppercased()
        if digits.hasPrefix("#") { digits.removeFirst() }
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit) else { return nil }
        return "#" + digits
    }

    var color: Color { Color(hex: value) }

    /// Its six hex digits as a number.
    var value: UInt32 { UInt32(hex.dropFirst(), radix: 16) ?? 0 }

    /// The colour it draws as: an old preset as the new one that looks closest, anything else itself.
    var drawn: ListColor {
        Self.oldPresets.first { $0.hex == hex }?.drawsAs ?? self
    }

    /// What the picker and VoiceOver call it: the name of the preset it draws as, or its hex.
    var accessibilityName: String {
        Self.presets.first { $0.color == drawn }?.name.capitalized ?? hex
    }

    static let white = ListColor(hex: "#FFFFFF")!
    static let black = ListColor(hex: "#000000")!
    static let red = ListColor(hex: "#FF7A70")!
    static let orange = ListColor(hex: "#FFA64D")!
    static let yellow = ListColor(hex: "#FFDC58")!
    static let green = ListColor(hex: "#7EDC8B")!
    static let teal = ListColor(hex: "#5FD9D0")!
    static let blue = ListColor(hex: "#74B9FF")!
    static let purple = ListColor(hex: "#B79CFF")!
    static let pink = ListColor(hex: "#FF90E8")!

    static let defaultCard = white
    /// Nothing draws a font colour any more (ADR-0018); a new List still stores one, as it always has.
    static let defaultFont = black

    struct Preset: Sendable {
        let name: String
        let color: ListColor
    }

    /// One family with Curatr's own yellow, blue and pink.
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

    /// The presets before ADR-0018, by the name or hex Lists stored, and the new one closest to each
    /// by eye: "yellow" was a lime and "orange" a mustard. The worker has the same table (`render.ts`).
    private static let oldPresets: [(name: String, hex: String, drawsAs: ListColor)] = [
        ("white", "#FFFFFF", .white),
        ("black", "#000000", .black),
        ("red", "#CC5C5C", .red),
        ("orange", "#CCB05C", .yellow),
        ("yellow", "#94CC5C", .green),
        ("green", "#5CCC78", .green),
        ("teal", "#5CCCCC", .teal),
        ("blue", "#5C78CC", .blue),
        ("purple", "#945CCC", .purple),
        ("pink", "#CC5CB0", .pink),
    ]
}

/// The same colour however it's stored.
extension ListColor: Hashable {
    static func == (lhs: ListColor, rhs: ListColor) -> Bool { lhs.hex == rhs.hex }
    func hash(into hasher: inout Hasher) { hasher.combine(hex) }
}
