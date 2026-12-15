import SwiftUI
import XCTest
@testable import Curatr

/// The colours a List draws in, all worked out from its card colour (ADR-0018): the card, the ink on it, and
/// the tint and accent that go with it.
final class ListPaletteTests: XCTestCase {
    func testEveryPresetsCardTintAndAccent() {
        let expected: [(name: String, card: String, tint: String, accent: String)] = [
            ("white", "#FFFFFF", "#FFE7A3", "#74B9FF"),
            ("black", "#000000", "#FFE7A3", "#74B9FF"),
            ("red", "#FF7A70", "#FFDAD7", "#FFA9A2"),
            ("orange", "#FFA64D", "#FFE6CD", "#FFC58B"),
            ("yellow", "#FFDC58", "#FFF5D0", "#FFE892"),
            ("green", "#7EDC8B", "#DBF5DF", "#ABE8B4"),
            ("teal", "#5FD9D0", "#D2F4F2", "#97E6E0"),
            ("blue", "#74B9FF", "#D8EBFF", "#A5D2FF"),
            ("purple", "#B79CFF", "#EBE3FF", "#D0BFFF"),
            ("pink", "#FF90E8", "#FFE0F9", "#FFB7F0"),
        ]
        XCTAssertEqual(ListColor.presets.map(\.name), expected.map(\.name))
        for (preset, row) in zip(ListColor.presets, expected) {
            let palette = ListPalette(card: preset.color)
            XCTAssertEqual(palette.card.hex, row.card, row.name)
            XCTAssertEqual(palette.tint.hex, row.tint, row.name)
            XCTAssertEqual(palette.accent.hex, row.accent, row.name)
        }
    }

    /// WCAG's bar for text, on everything a List's palette puts text on.
    func testInkReadsOnEveryPresetsCardTintAndAccent() {
        for preset in ListColor.presets {
            let palette = ListPalette(card: preset.color)
            assertReads(palette.ink, on: palette.card, "\(preset.name) card")
            assertReads(palette.tint.ink, on: palette.tint, "\(preset.name) tint")
            assertReads(palette.accent.ink, on: palette.accent, "\(preset.name) accent")
        }
    }

    /// Supporting text is softened only where it still reads.
    func testSupportingInkReadsOnEveryPresetAndAnyStoredHex() {
        let hexes = ListColor.presets.map(\.color.hex) + ["#777777", "#1B2A49", "#DFF5E1", "#C0392B", "#3366FF"]
        for hex in hexes {
            let palette = ListPalette(card: ListColor(stored: hex)!)
            let (ink, card) = (palette.ink.value, palette.card.value)
            let blended = [16, 8, 0].map { shift -> Double in
                let over = Double((ink >> UInt32(shift)) & 0xFF), under = Double((card >> UInt32(shift)) & 0xFF)
                return (over * palette.supportingInkOpacity + under * (1 - palette.supportingInkOpacity)) / 255
            }
            let ratio = StatusBarColor.contrast(
                StatusBarColor.luminance(red: blended[0], green: blended[1], blue: blended[2]), palette.card.luminance
            )
            XCTAssertGreaterThanOrEqual(ratio, 4.5, hex)
        }
        XCTAssertEqual(ListPalette(card: .teal).supportingInkOpacity, 0.75)
    }

    func testInkIsBlackOnEveryPresetButBlack() {
        for preset in ListColor.presets {
            XCTAssertEqual(ListPalette(card: preset.color).ink, preset.name == "black" ? .white : .black, preset.name)
        }
    }

    // MARK: - A second colour

    /// Every preset but the card's own, in the presets' order.
    func testASecondColourMayBeAnyPresetButTheCards() {
        XCTAssertEqual(
            ListPalette.secondColors(for: .red).map(\.hex),
            ["#FFFFFF", "#000000", "#FFA64D", "#FFDC58", "#7EDC8B", "#5FD9D0", "#74B9FF", "#B79CFF", "#FF90E8"]
        )
        XCTAssertFalse(ListPalette.secondColors(for: .white).contains(.white))
        // An old preset's card offers all but the one it draws as.
        XCTAssertFalse(ListPalette.secondColors(for: ListColor(stored: "yellow")!).contains(.green))
    }

    /// The icon, the label areas and the chips all take it, and the text on them reads.
    func testASecondColourColoursTheIconTheTintAndTheAccent() {
        let palette = ListPalette(card: .red, second: .teal)
        XCTAssertEqual(palette.glyph, .teal)
        XCTAssertEqual(palette.tint, .teal)
        XCTAssertEqual(palette.accent, .teal)
        XCTAssertEqual(palette.card, .red)
        XCTAssertEqual(palette.ink, .black)
    }

    /// WCAG's bar for text, on the label areas and chips of every card with every second colour.
    func testTextReadsOnEverySecondColourOnEveryCard() {
        for card in ListColor.presets.map(\.color) {
            for second in ListPalette.secondColors(for: card) {
                let palette = ListPalette(card: card, second: second)
                assertReads(palette.tint.ink, on: palette.tint, "\(card.hex) + \(second.hex) tint")
                assertReads(palette.accent.ink, on: palette.accent, "\(card.hex) + \(second.hex) accent")
            }
        }
    }

    /// Black takes white text on its label areas and chips.
    func testBlackAsTheSecondColourTakesWhiteText() {
        let palette = ListPalette(card: .yellow, second: .black)
        XCTAssertEqual(palette.glyph, .black)
        XCTAssertEqual(palette.tint, .black)
        XCTAssertEqual(palette.tint.ink, .white)
        XCTAssertEqual(palette.accent.ink, .white)
    }

    /// White is a pure white icon, but an off-white behind labels and chips, apart from the white
    /// values beside them.
    func testWhiteAsTheSecondColourIsAnOffWhiteBehindLabelsAndChips() {
        let palette = ListPalette(card: .blue, second: .white)
        XCTAssertEqual(palette.glyph, .white)
        XCTAssertEqual(palette.tint.hex, "#EFEFEF")
        XCTAssertEqual(palette.accent.hex, "#EFEFEF")
        XCTAssertEqual(palette.tint.ink, .black)
    }

    /// Automatic, or the card's own colour, looks exactly as it did before there was a second colour.
    func testAutomaticOrTheCardsOwnColourLooksAsBefore() {
        for preset in ListColor.presets {
            let before = ListPalette(card: preset.color)
            for second in [nil, preset.color] {
                let palette = ListPalette(card: preset.color, second: second)
                XCTAssertEqual(palette, before, preset.name)
                XCTAssertNil(palette.second, preset.name)
                XCTAssertEqual(palette.glyph, before.ink, preset.name)
            }
        }
    }

    /// A white card keeps Curatr's own page, but its labels and chips take the second colour.
    func testADefaultListsPageTakesTheSecondColourForLabelsAndChips() {
        let page = ListPalette(card: .white, second: .pink).page
        XCTAssertEqual(hex(page.background), 0xFFF7E8)
        XCTAssertEqual(hex(page.tint), 0xFF90E8)
        XCTAssertEqual(hex(page.accent), 0xFF90E8)
        XCTAssertEqual(hex(page.onTint), 0x000000)
        XCTAssertEqual(hex(ListPalette(card: .white).page.tint), 0xFFE7A3)
    }

    // MARK: - Dark mode

    /// Left on the default card, a List draws as dark mode's surface with white ink and glyph, keeping
    /// light's tint and accent, the only ones its Entry's spec sheet uses (#289).
    func testTheDefaultCardInDarkIsTheDarkSurfaceWithWhiteInk() {
        let palette = ListPalette(card: .defaultCard, in: .dark)
        XCTAssertEqual(palette.card.hex, "#1C1C1C")
        XCTAssertEqual(palette.ink, .white)
        XCTAssertEqual(palette.glyph, .white)
        XCTAssertEqual(palette.tint.hex, "#FFE7A3")
        XCTAssertEqual(palette.accent.hex, "#74B9FF")
        XCTAssertEqual(ListPalette(card: .defaultCard, in: .light).card.hex, "#FFFFFF")
    }

    /// Colours an owner chose draw exactly as in light.
    func testChosenColoursDrawTheSameInDark() {
        for preset in ListColor.presets where preset.color != .defaultCard {
            for second in [nil, ListColor.teal, .black] {
                XCTAssertEqual(
                    ListPalette(card: preset.color, second: second, in: .dark),
                    ListPalette(card: preset.color, second: second, in: .light),
                    preset.name
                )
            }
        }
    }

    /// The sticker's border and extrusion: white on a card whose ink is white, black on the rest.
    func testTheStickersRimIsWhiteOnADarkCardAndBlackOnTheRest() {
        XCTAssertEqual(ListPalette(card: .black).stickerRim, .white)
        XCTAssertEqual(ListPalette(card: .black, in: .dark).stickerRim, .white)
        XCTAssertEqual(ListPalette(card: .defaultCard, in: .dark).stickerRim, .white)
        XCTAssertEqual(ListPalette(card: .defaultCard).stickerRim, .black)
        XCTAssertEqual(ListPalette(card: .red, in: .dark).stickerRim, .black)
    }

    /// A glyph that would vanish into its rim drops its border for a halo: dark on black, light on white.
    func testAGlyphThatWouldVanishIntoItsRimGetsAHalo() {
        XCTAssertTrue(ListPalette(card: .red, second: .black).gapsGlyph)
        XCTAssertFalse(ListPalette(card: .red, second: .yellow).gapsGlyph)
        XCTAssertTrue(ListPalette(card: .black).gapsGlyph, "white ink on the white rim")
        XCTAssertTrue(ListPalette(card: .black, second: .yellow).gapsGlyph)
        XCTAssertFalse(ListPalette(card: .red, second: .blue).gapsGlyph)
        XCTAssertTrue(ListPalette(card: .defaultCard, in: .dark).gapsGlyph)
        XCTAssertTrue(ListPalette(card: .defaultCard).gapsGlyph, "black ink on the black rim, as before")
    }

    /// A default List's screen keeps the page of the appearance it was worked out for, fixed, so the
    /// content drawn light on it doesn't turn its ground light too.
    func testADefaultListsPageIsFixedToItsAppearance() {
        let dark = ListPalette(card: .defaultCard, second: .pink, in: .dark).page
        XCTAssertEqual(resolved(dark.background, in: .light), 0x000000)
        XCTAssertEqual(resolved(dark.text, in: .light), 0xFFFFFF)
        XCTAssertEqual(hex(dark.tint), 0xFF90E8)
        let light = ListPalette(card: .defaultCard, in: .light).page
        XCTAssertEqual(resolved(light.background, in: .dark), 0xFFF7E8)
        XCTAssertEqual(light.statusBar, .ground)
    }

    /// Separators, menus and dialogs over a List's screen go dark only on dark mode's own black page:
    /// over a List's own colours they're light's, whatever the appearance.
    func testAListsChromeIsDarkOnlyOnDarkModesOwnPage() {
        XCTAssertEqual(ListPalette(card: .defaultCard, in: .dark).page.chrome, .dark)
        XCTAssertEqual(ListPalette(card: .defaultCard, in: .light).page.chrome, .light)
        XCTAssertEqual(ListPalette(card: .teal, in: .dark).page.chrome, .light)
        XCTAssertEqual(ListPalette(card: .black, in: .dark).page.chrome, .light)
        XCTAssertNil(CuratrPage.standard.chrome)
    }

    // MARK: - Colours Lists already have

    /// The presets before ADR-0018 draw as the new one that looks closest, whichever way they were stored.
    func testAnOldPresetDrawsAsTheNearestNewOne() {
        let nearest: [(name: String, hex: String, drawn: String)] = [
            ("red", "#CC5C5C", "#FF7A70"),
            ("orange", "#CCB05C", "#FFDC58"),
            ("yellow", "#94CC5C", "#7EDC8B"),
            ("green", "#5CCC78", "#7EDC8B"),
            ("teal", "#5CCCCC", "#5FD9D0"),
            ("blue", "#5C78CC", "#74B9FF"),
            ("purple", "#945CCC", "#B79CFF"),
            ("pink", "#CC5CB0", "#FF90E8"),
            ("white", "#FFFFFF", "#FFFFFF"),
            ("black", "#000000", "#000000"),
        ]
        for old in nearest {
            XCTAssertEqual(ListPalette(card: ListColor(stored: old.name)!).card.hex, old.drawn, old.name)
            XCTAssertEqual(ListPalette(card: ListColor(stored: old.hex.lowercased())!).card.hex, old.drawn, old.hex)
        }
    }

    func testAStoredDarkHexKeepsItsColourWithTheDefaultsTintAndAccent() {
        let palette = ListPalette(card: ListColor(stored: "#1B2A49")!)
        XCTAssertEqual(palette.card.hex, "#1B2A49")
        XCTAssertEqual(palette.ink, .white)
        XCTAssertEqual(palette.tint.hex, "#FFE7A3")
        XCTAssertEqual(palette.accent.hex, "#74B9FF")
    }

    func testAStoredMidHexKeepsItsColourWithItsOwnTintAndAccent() {
        let palette = ListPalette(card: ListColor(stored: "#C0A080")!)
        XCTAssertEqual(palette.card.hex, "#C0A080")
        XCTAssertEqual(palette.ink, .black)
        XCTAssertEqual(palette.tint.hex, "#EDE4DB")
        XCTAssertEqual(palette.accent.hex, "#D6C1AC")
    }

    /// Mixed any lighter it would vanish into the white beside it.
    func testAStoredVeryLightHexIsItsOwnTintAndAccent() {
        let palette = ListPalette(card: ListColor(stored: "#DFF5E1")!)
        XCTAssertEqual(palette.card.hex, "#DFF5E1")
        XCTAssertEqual(palette.tint.hex, "#DFF5E1")
        XCTAssertEqual(palette.accent.hex, "#DFF5E1")
    }

    /// Whatever hex is stored, its text reads: the rules can't leave a mid grey with no ink that does.
    func testInkReadsOnAnyStoredHex() {
        for red in stride(from: 0, through: 255, by: 51) {
            for green in stride(from: 0, through: 255, by: 51) {
                for blue in stride(from: 0, through: 255, by: 51) {
                    let hex = String(format: "#%02X%02X%02X", red, green, blue)
                    let palette = ListPalette(card: ListColor(stored: hex)!)
                    assertReads(palette.ink, on: palette.card, "\(hex) card")
                    assertReads(palette.tint.ink, on: palette.tint, "\(hex) tint")
                    assertReads(palette.accent.ink, on: palette.accent, "\(hex) accent")
                }
            }
        }
    }

    // MARK: - The screen's ground

    func testAListsScreenTakesItsCardAndWhatGoesWithIt() {
        let page = ListPalette(card: .teal).page
        XCTAssertEqual(hex(page.background), 0x5FD9D0)
        XCTAssertEqual(hex(page.text), 0x000000)
        XCTAssertEqual(hex(page.tint), 0xD2F4F2)
        XCTAssertEqual(hex(page.onTint), 0x000000)
        XCTAssertEqual(hex(page.accent), 0x97E6E0)
        XCTAssertEqual(hex(page.onAccent), 0x000000)
        XCTAssertEqual(page.statusBar, .black)
    }

    func testABlackListsScreenHasWhiteTextAndBlackOnItsTint() {
        let page = ListPalette(card: .black).page
        XCTAssertEqual(hex(page.background), 0x000000)
        XCTAssertEqual(hex(page.text), 0xFFFFFF)
        XCTAssertEqual(hex(page.tint), 0xFFE7A3)
        XCTAssertEqual(hex(page.onTint), 0x000000)
        XCTAssertEqual(page.statusBar, .white)
    }

    /// White is the default: its screen is Curatr's own cream, not the white of a card.
    func testAWhiteListsScreenIsCuratrsOwn() {
        let page = ListPalette(card: .white).page
        XCTAssertEqual(hex(page.background), 0xFFF7E8)
        XCTAssertEqual(hex(page.tint), 0xFFE7A3)
        XCTAssertEqual(hex(page.accent), 0x74B9FF)
    }

    // MARK: - Helpers

    private func assertReads(_ ink: ListColor, on ground: ListColor, _ what: String, line: UInt = #line) {
        let ratio = StatusBarColor.contrast(ink.luminance, ground.luminance)
        XCTAssertGreaterThanOrEqual(ratio, 4.5, what, line: line)
    }

    private func resolved(_ color: Color, in style: UIUserInterfaceStyle) -> UInt32 {
        hex(Color(UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))))
    }

    private func hex(_ color: Color) -> UInt32 {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ component: CGFloat) -> UInt32 { UInt32((component * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}
