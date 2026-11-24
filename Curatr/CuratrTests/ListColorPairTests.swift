import SwiftUI
import XCTest
@testable import Curatr

/// A List's colours as they draw (#251): an owner's chosen colour stays as chosen, and one still on
/// its default takes Curatr's own surface and text as far as the List stays readable on that surface.
final class ListColorPairTests: XCTestCase {
    /// Curatr's one look, and the traits to resolve a colour under.
    private var everyTheme: [(name: String, traits: UITraitCollection, palette: CuratrTheme)] {
        [("neobrutalism", UITraitCollection(), .neobrutalism)]
    }

    /// A List left on white and black has no colours of its own to keep, so it follows the theme.
    func testTheDefaultPairDrawsInTheThemesColours() {
        let pair = ListColorPair(card: .defaultCard, font: .defaultFont)
        XCTAssertTrue(pair.cardIsDefault)
        XCTAssertTrue(pair.fontIsDefault)
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), hex(theme.palette.surface), theme.name)
            XCTAssertEqual(hex(pair.drawnFont, theme.traits), hex(theme.palette.text), theme.name)
            XCTAssertEqual(pair.statusBar(in: theme.palette), .ground, theme.name)
        }
    }

    func testChosenColoursDrawAsTheOwnerChoseInEveryTheme() {
        let pair = ListColorPair(card: .teal, font: .white)
        XCTAssertFalse(pair.cardIsDefault)
        XCTAssertFalse(pair.fontIsDefault)
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), 0x5CCCCC, theme.name)
            XCTAssertEqual(hex(pair.drawnFont, theme.traits), 0xFFFFFF, theme.name)
        }
    }

    /// Choosing a font that reads on the theme's card mustn't turn the untouched card white under it.
    func testAnUntouchedCardFollowsTheThemeUnderAChosenFontThatReadsThere() {
        let pair = ListColorPair(card: .defaultCard, font: .red)
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), hex(theme.palette.surface), theme.name)
            XCTAssertEqual(hex(pair.drawnFont, theme.traits), 0xCC5C5C, theme.name)
        }
    }

    /// Navy text can't be read on a dark theme's card, where that List would keep the white card it
    /// was made with; Neobrutalism's card is light, so there it reads and the card follows.
    func testAnUntouchedCardFollowsALightThemeUnderADarkFont() {
        let navy = ListColor(hex: "#1B2A49")!
        let pair = ListColorPair(card: .defaultCard, font: navy)
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), hex(theme.palette.surface), theme.name)
            XCTAssertEqual(pair.statusBar(in: theme.palette), .ground, theme.name)
        }
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnFont, theme.traits), 0x1B2A49, theme.name)
        }
    }

    /// An untouched font is black or white, whichever reads on the card chosen, in every theme: the
    /// theme's text could be lost on yellow, or on a black card.
    func testAnUntouchedFontReadsAgainstAChosenCard() {
        let cases: [(ListColor, UInt32)] = [
            (.yellow, 0x000000), (.teal, 0x000000), (.black, 0xFFFFFF), (ListColor(hex: "#1B2A49")!, 0xFFFFFF),
        ]
        for (card, font) in cases {
            for theme in everyTheme {
                XCTAssertEqual(hex(ListColorPair(card: card, font: .defaultFont).drawnFont, theme.traits), font, "\(card.hex) \(theme.name)")
            }
        }
    }

    func testTheStatusBarOverAChosenCardReadsAgainstThatCard() {
        for theme in everyTheme {
            XCTAssertEqual(ListColorPair(card: .black, font: .white).statusBar(in: theme.palette), .white, theme.name)
            XCTAssertEqual(ListColorPair(card: .teal, font: .white).statusBar(in: theme.palette), .black, theme.name)
        }
    }

    /// A List's screen takes its card colour behind everything and its font colour on it.
    func testAChosenCardIsTheScreensGroundWithTheFontOnIt() {
        let page = ListColorPair(card: .black, font: .yellow).page
        XCTAssertEqual(hex(page.background), 0x000000)
        XCTAssertEqual(hex(page.text), 0x94CC5C)
        XCTAssertEqual(page.statusBar, .white)
    }

    /// An untouched font on a chosen card is whichever of black or white reads there, as on the card.
    func testAnUntouchedFontOnAChosenCardsScreenReadsThere() {
        let page = ListColorPair(card: .black, font: .defaultFont).page
        XCTAssertEqual(hex(page.text), 0xFFFFFF)
    }

    /// Left on white and black, the screen is Curatr's own: cream, not the white of a card.
    func testTheDefaultPairLeavesTheScreenAsCuratrsOwn() {
        XCTAssertEqual(ListColorPair(card: .defaultCard, font: .defaultFont).page, .standard)
    }

    /// A chosen font on an untouched card colours the text on Curatr's own ground.
    func testAChosenFontOnAnUntouchedCardKeepsCuratrsGround() {
        let page = ListColorPair(card: .defaultCard, font: .red).page
        XCTAssertEqual(hex(page.background), hex(CuratrTheme.neobrutalism.background))
        XCTAssertEqual(hex(page.text), 0xCC5C5C)
        XCTAssertEqual(page.statusBar, .ground)
    }

    /// Text on a List's own colours is outlined in black where the outline can be seen: every
    /// coloured preset and white, but not black or the darkest inks. A List left on Curatr's own
    /// colours isn't.
    func testTextOnAListsOwnColoursIsOutlinedWhereTheOutlineShows() {
        for color in [ListColor.white, .yellow, .teal, .green, .orange, .pink, .red, .blue, .purple] {
            XCTAssertTrue(ListColorPair(card: .black, font: color).page.outlinesText, color.hex)
        }
        XCTAssertTrue(ListColorPair(card: .black, font: .defaultFont).page.outlinesText)
        XCTAssertTrue(ListColorPair(card: .defaultCard, font: .red).page.outlinesText)
        for hex in ["#000000", "#1B2A49", "#555555"] {
            XCTAssertFalse(ListColorPair(card: .teal, font: ListColor(hex: hex)!).page.outlinesText, hex)
        }
        // An untouched font on a light card is drawn black, so it isn't.
        XCTAssertFalse(ListColorPair(card: .teal, font: .defaultFont).page.outlinesText)
        XCTAssertFalse(ListColorPair(card: .defaultCard, font: .defaultFont).page.outlinesText)
    }

    private func hex(_ color: Color, _ traits: UITraitCollection? = nil) -> UInt32 {
        var uiColor = UIColor(color)
        if let traits { uiColor = uiColor.resolvedColor(with: traits) }
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ component: CGFloat) -> UInt32 { UInt32((component * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}
