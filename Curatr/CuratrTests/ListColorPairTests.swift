import XCTest
@testable import Curatr

final class ListColorPairTests: XCTestCase {
    /// A List left on white and black has no colours of its own to keep, so it follows the theme.
    func testTheDefaultPairDrawsInTheThemesColours() {
        let pair = ListColorPair(card: .defaultCard, font: .defaultFont)
        XCTAssertTrue(pair.cardIsDefault)
        XCTAssertTrue(pair.fontIsDefault)
        XCTAssertEqual(pair.drawnCard, CuratrColor.surface)
        XCTAssertEqual(pair.drawnFont, CuratrColor.text)
    }

    func testChosenColoursDrawAsTheOwnerChose() {
        let pair = ListColorPair(card: .teal, font: .white)
        XCTAssertFalse(pair.cardIsDefault)
        XCTAssertFalse(pair.fontIsDefault)
        XCTAssertEqual(pair.drawnCard, ListColor.teal.color)
        XCTAssertEqual(pair.drawnFont, ListColor.white.color)
    }

    /// Choosing a white font on dark mustn't turn the untouched card white under it.
    func testAnUntouchedCardKeepsFollowingTheThemeUnderAChosenFont() {
        for font in [ListColor.white, .red, .teal] {
            let pair = ListColorPair(card: .defaultCard, font: font)
            XCTAssertTrue(pair.cardIsDefault)
            XCTAssertFalse(pair.fontIsDefault)
            XCTAssertEqual(pair.drawnCard, CuratrColor.surface, font.hex)
            XCTAssertEqual(pair.drawnFont, font.color, font.hex)
        }
    }

    /// Navy text can't be read on Charcoal's card, so that List keeps the white card it was made
    /// with, on every theme.
    func testAnUntouchedCardStaysWhiteUnderAFontTooDarkForTheDarkCard() {
        let navy = ListColor(hex: "#1B2A49")!
        let pair = ListColorPair(card: .defaultCard, font: navy)
        XCTAssertEqual(pair.drawnCard, ListColor.white.color)
        XCTAssertEqual(pair.drawnFont, navy.color)
        XCTAssertEqual(pair.statusBar, .black)
    }

    /// An untouched font is black or white, whichever reads on the card chosen, on every theme: the
    /// theme's near-white text would be lost on yellow, and its black on a black card.
    func testAnUntouchedFontReadsAgainstAChosenCard() {
        XCTAssertEqual(ListColorPair(card: .yellow, font: .defaultFont).drawnFont, ListColor.black.color)
        XCTAssertEqual(ListColorPair(card: .teal, font: .defaultFont).drawnFont, ListColor.black.color)
        XCTAssertEqual(ListColorPair(card: .black, font: .defaultFont).drawnFont, ListColor.white.color)
        XCTAssertEqual(ListColorPair(card: ListColor(hex: "#1B2A49")!, font: .defaultFont).drawnFont, ListColor.white.color)
    }

    /// A card following the theme is the ground's, so the status bar over it reads as it does there.
    func testTheStatusBarOverACardFollowingTheThemeIsTheGrounds() {
        XCTAssertEqual(ListColorPair(card: .defaultCard, font: .defaultFont).statusBar, .ground)
        XCTAssertEqual(ListColorPair(card: .defaultCard, font: .red).statusBar, .ground)
    }

    func testTheStatusBarOverAChosenCardReadsAgainstThatCard() {
        XCTAssertEqual(ListColorPair(card: .black, font: .white).statusBar, .white)
        XCTAssertEqual(ListColorPair(card: .teal, font: .white).statusBar, .black)
    }
}
