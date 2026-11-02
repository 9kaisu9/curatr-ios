import XCTest
@testable import Curatr

final class ListColorPairTests: XCTestCase {
    /// A List left on white and black has no colours of its own to keep, so it follows the theme.
    func testTheDefaultPairDrawsInTheThemesColours() {
        let pair = ListColorPair(card: .defaultCard, font: .defaultFont)
        XCTAssertTrue(pair.isDefault)
        XCTAssertEqual(pair.drawnCard, CuratrColor.surface)
        XCTAssertEqual(pair.drawnFont, CuratrColor.text)
    }

    func testAnyOtherPairDrawsAsItsOwnerChose() {
        let pair = ListColorPair(card: .teal, font: .white)
        XCTAssertFalse(pair.isDefault)
        XCTAssertEqual(pair.drawnCard, ListColor.teal.color)
        XCTAssertEqual(pair.drawnFont, ListColor.white.color)
    }

    /// Only both together are the default: white with a red font is the owner's choice of white.
    func testOneDefaultColourAloneIsNotTheDefaultPair() {
        let pair = ListColorPair(card: .defaultCard, font: .red)
        XCTAssertFalse(pair.isDefault)
        XCTAssertEqual(pair.drawnCard, ListColor.white.color)
        XCTAssertEqual(pair.drawnFont, ListColor.red.color)
    }

    /// The default card is the theme's, so the status bar over it reads as it does on the ground.
    func testTheStatusBarOverADefaultCardIsTheGrounds() {
        XCTAssertEqual(ListColorPair(card: .defaultCard, font: .defaultFont).statusBar, .ground)
    }

    func testTheStatusBarOverAnOwnersCardReadsAgainstThatCard() {
        XCTAssertEqual(ListColorPair(card: .black, font: .white).statusBar, .white)
        XCTAssertEqual(ListColorPair(card: .teal, font: .white).statusBar, .black)
        XCTAssertEqual(ListColorPair(card: .white, font: .red).statusBar, .black)
    }
}
