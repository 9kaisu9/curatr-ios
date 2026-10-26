import XCTest
@testable import Curatr

final class ListCardFaceTests: XCTestCase {
    func testACardHoldsItsDescriptionLineOnlyWhenItsRowPartnerHasADescription() {
        // Rows: [Hikes, Books], [Coffee, Films], [Wine]
        let descriptions = ["", "Everything since I started", "", "", ""]

        XCTAssertTrue(ListCardFace.holdsDescriptionLine(at: 0, among: descriptions))
        XCTAssertFalse(ListCardFace.holdsDescriptionLine(at: 1, among: descriptions))
        XCTAssertFalse(ListCardFace.holdsDescriptionLine(at: 2, among: descriptions))
        XCTAssertFalse(ListCardFace.holdsDescriptionLine(at: 3, among: descriptions))
    }

    func testTheLastCardAloneInItsRowHoldsNoLine() {
        XCTAssertFalse(ListCardFace.holdsDescriptionLine(at: 2, among: ["A", "B", ""]))
    }

    func testTheSecondCardInARowLooksBackAtTheFirst() {
        XCTAssertTrue(ListCardFace.holdsDescriptionLine(at: 1, among: ["Flat whites", ""]))
    }
}
