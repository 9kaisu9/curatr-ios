import SwiftUI

/// Every colour a List draws in, worked out from its card colour alone (ADR-0018), so they always go
/// together and their text always reads.
struct ListPalette: Hashable, Sendable {
    /// Behind its card, and behind its own screen and its Entries' unless it's the default.
    let card: ListColor
    /// A light step of the card, for label areas.
    let tint: ListColor
    /// A step between the card and the tint, for values shown as chips.
    let accent: ListColor
    /// Text and symbols on the card: black or white, whichever reads.
    var ink: ListColor { card.ink }

    /// How far towards white the tint and the accent are mixed.
    private static let tintMix = 0.72
    private static let accentMix = 0.35
    /// A card at least this luminous is its own tint and accent: mixed any lighter, they'd vanish
    /// into the white beside them. Lighter than every coloured preset.
    private static let lightestMixed = 0.8

    init(card chosen: ListColor) {
        card = chosen.drawn
        if card == .defaultCard || card.ink == .white {
            // The default, and any dark card, whose own light steps come out grey.
            tint = Self.defaultTint
            accent = Self.defaultAccent
        } else if card.luminance >= Self.lightestMixed {
            tint = card
            accent = card
        } else {
            tint = card.mixedWithWhite(Self.tintMix)
            accent = card.mixedWithWhite(Self.accentMix)
        }
    }

    /// Curatr's tinted surface and selected blue, as `CuratrTheme.neobrutalism` has them.
    private static let defaultTint = ListColor(hex: "#FFE7A3")!
    private static let defaultAccent = ListColor(hex: "#74B9FF")!

    /// The ground of the List's own screen and its Entries', and what's drawn on it: Curatr's own for
    /// a List left on the default.
    var page: CuratrPage {
        card == .defaultCard ? .standard : CuratrPage(list: self)
    }
}

extension ListColor {
    /// Black or white, whichever contrasts more with it: at least 4.58:1 on any colour.
    var ink: ListColor {
        StatusBarColor.over(luminance: luminance) == .white ? .white : .black
    }

    fileprivate func mixedWithWhite(_ amount: Double) -> ListColor {
        let channels = [16, 8, 0].map { shift in
            let channel = Double((value >> UInt32(shift)) & 0xFF)
            return Int((channel + (255 - channel) * amount).rounded())
        }
        return ListColor(hex: String(format: "#%02X%02X%02X", channels[0], channels[1], channels[2])) ?? self
    }
}
