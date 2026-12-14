import XCTest
@testable import Curatr

final class ListDetailsTests: XCTestCase {
    func testANameWithinTheLimitIsLeftAlone() {
        let name = String(repeating: "ö", count: ListDetails.nameLimit)

        XCTAssertEqual(ListDetails.capped(name: name), name)
    }

    func testALongerNameIsCutToTheLimit() {
        let capped = ListDetails.capped(name: "Stuttgarter Aussichtspunkte mit Blick über das Neckartal")

        XCTAssertEqual(capped, "Stuttgarter Aussichtspunkte mit Blick üb")
        XCTAssertEqual(capped.unicodeScalars.count, ListDetails.nameLimit)
    }

    func testAnEmojiThatWouldNotFitWholeIsDroppedWhole() {
        // 39 letters leave room for one scalar, and a thumbs-up with a skin tone is two.
        let capped = ListDetails.capped(name: String(repeating: "a", count: 39) + "👍🏽")

        XCTAssertEqual(capped, String(repeating: "a", count: 39))
    }

    // MARK: - Second colour

    func testAListStartsWithAnAutomaticSecondColour() {
        XCTAssertNil(ListDetails(name: "Food").secondColor)
    }

    func testTheSecondColourColoursThePalette() {
        let details = ListDetails(name: "Food", cardColor: .red, secondColor: .teal)

        XCTAssertEqual(details.palette(in: .light).glyph, .teal)
    }

    /// The card can't be its own second colour: changing it to match goes back to automatic.
    func testChangingTheCardToTheSecondColourMakesItAutomatic() {
        var details = ListDetails(name: "Food", cardColor: .red, secondColor: .teal)

        details.cardColor = .blue
        XCTAssertEqual(details.secondColor, .teal)

        details.cardColor = .teal
        XCTAssertNil(details.secondColor)
    }
}
