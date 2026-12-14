import SwiftUI
import UIKit

/// Every colour a List draws in, worked out from its card colour and, if its owner chose one, its
/// second colour (ADR-0018), so they always go together and their text always reads.
struct ListPalette: Hashable, Sendable {
    /// Behind its card, and behind its own screen and its Entries' unless it's the default. Left on
    /// the default, it's Curatr's own surface for the appearance: white, or dark mode's near-black.
    let card: ListColor
    /// The second colour its owner chose, or nil for automatic. Never the card's own colour.
    let second: ListColor?
    /// For label areas: the second colour, or else a light step of the card.
    let tint: ListColor
    /// For values shown as chips: the second colour, or else a step between the card and the tint.
    let accent: ListColor
    /// Text on the card: black or white, whichever reads.
    var ink: ListColor { card.ink }
    /// A symbol icon's glyph: the second colour, or else the ink.
    var glyph: ListColor { second ?? ink }
    /// A symbol sticker's border and extrusion (`ListSymbolSticker`): white on a card whose ink is
    /// white, where black would vanish, and black on every other card, the same in both appearances.
    var stickerRim: ListColor { ink }
    /// Whether the glyph would vanish into its sticker's rim, a dark glyph on black or a light one on
    /// white, and so drops its border for a halo of card colour.
    var gapsGlyph: Bool { stickerRim == .black ? glyph.ink == .white : glyph.ink == .black }

    /// The appearance a List left on the default card was worked out for, which its own screen's
    /// ground keeps (`page`); nil for a List with a card colour of its own, which draws the same in both.
    private let defaultAppearance: ColorScheme?

    /// How far towards white the tint and the accent are mixed.
    private static let tintMix = 0.72
    private static let accentMix = 0.35
    /// A card at least this luminous is its own tint and accent: mixed any lighter, they'd vanish
    /// into the white beside them. Lighter than every coloured preset.
    private static let lightestMixed = 0.8

    /// `appearance` matters only to a List left on the default card.
    init(card chosen: ListColor, second chosenSecond: ListColor? = nil, in appearance: ColorScheme = .light) {
        let isDefault = chosen.drawn == .defaultCard
        defaultAppearance = isDefault ? appearance : nil
        card = isDefault ? ListColor(CuratrTheme.neobrutalism(for: appearance).surface) : chosen.drawn
        second = Self.second(chosenSecond, on: chosen)
        if let second {
            // White behind labels and chips would vanish into the white values beside them.
            tint = second == .white ? Self.offWhite : second
            accent = tint
        } else if isDefault || card.ink == .white {
            // The default, and any dark card, whose own light steps come out grey. Light mode's in
            // both appearances, as only the Entry's spec sheet, which stays light, uses them.
            tint = Self.defaultTint
            accent = Self.defaultAccent
        } else if card.luminance >= Self.lightestMixed {
            tint = card
            accent = card
        } else {
            tint = card.mixed(with: .white, Self.tintMix)
            accent = card.mixed(with: .white, Self.accentMix)
        }
    }

    /// `chosen` as the second colour on `card`, as it draws: nil, automatic, if it's the card's own.
    /// The one home of that rule, for the palette, `ListDetails` and the picker alike.
    static func second(_ chosen: ListColor?, on card: ListColor) -> ListColor? {
        chosen.map(\.drawn).flatMap { $0 == card.drawn ? nil : $0 }
    }

    /// What an owner may pick as the second colour on `card`: every preset but the one it draws as.
    static func secondColors(for card: ListColor) -> [ListColor] {
        ListColor.presets.map(\.color).filter { $0 != card.drawn }
    }

    private static let offWhite = ListColor(hex: "#EFEFEF")!
    private static let defaultTint = ListColor(CuratrTheme.neobrutalism(for: .light).tintedSurface)
    private static let defaultAccent = ListColor(CuratrTheme.neobrutalism(for: .light).selected)

    /// How strongly the ink shows for supporting text: softened, unless that wouldn't read on this
    /// card, as on a mid grey.
    var supportingInkOpacity: Double {
        let softened = card.mixed(with: ink, Self.supportingMix)
        return StatusBarColor.contrast(softened.luminance, card.luminance) >= 4.5 ? Self.supportingMix : 1
    }

    private static let supportingMix = 0.75

    /// The ground of the List's own screen and its Entries', and what's drawn on it: Curatr's own page
    /// for a List left on the default, in the appearance it was worked out for.
    var page: CuratrPage {
        defaultAppearance.map { CuratrPage(standardWith: self, in: $0) } ?? CuratrPage(list: self)
    }
}

extension ListColor {
    /// Black or white, whichever contrasts more with it: at least 4.58:1 on any colour.
    var ink: ListColor {
        StatusBarColor.over(luminance: luminance) == .white ? .white : .black
    }

    /// This colour moved `amount` of the way to `other`.
    fileprivate func mixed(with other: ListColor, _ amount: Double) -> ListColor {
        func channel(_ shift: UInt32) -> Double {
            let (from, to) = (Double((value >> shift) & 0xFF), Double((other.value >> shift) & 0xFF))
            return (from + (to - from) * amount).rounded()
        }
        return ListColor(red: channel(16), green: channel(8), blue: channel(0))
    }

    /// One of the look's colours.
    fileprivate init(_ color: Color) {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(red: red * 255, green: green * 255, blue: blue * 255)
    }

    private init(red: Double, green: Double, blue: Double) {
        let channels = [red, green, blue].map { String(format: "%02X", Int($0.rounded())) }
        self.init(hex: channels.joined())!
    }
}
