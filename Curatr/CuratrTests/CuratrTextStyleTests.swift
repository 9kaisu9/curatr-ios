import SwiftUI
import XCTest
@testable import Curatr

final class CuratrTextStyleTests: XCTestCase {
    func testTitlesStepDownFromHeroToScreenToModalToSection() {
        XCTAssertGreaterThan(CuratrTextStyle.heroTitle.size, CuratrTextStyle.screenTitle.size)
        XCTAssertGreaterThan(CuratrTextStyle.screenTitle.size, CuratrTextStyle.modalTitle.size)
        XCTAssertGreaterThan(CuratrTextStyle.modalTitle.size, CuratrTextStyle.sectionTitle.size)
        XCTAssertGreaterThan(CuratrTextStyle.sectionTitle.size, CuratrTextStyle.body.size)
    }

    func testBodyOutranksSecondaryWhichOutranksCaption() {
        XCTAssertGreaterThan(CuratrTextStyle.body.size, CuratrTextStyle.secondary.size)
        XCTAssertGreaterThan(CuratrTextStyle.secondary.size, CuratrTextStyle.caption.size)
    }

    /// A row title also heads a Field's value, or an input: the value's size, told apart by its
    /// bold voice and held in the text colour.
    func testARowTitleHeadsAValueByWeightAlone() {
        let rowTitle = CuratrTextStyle.rowTitle
        XCTAssertEqual(rowTitle.size, CuratrTextStyle.body.size)
        XCTAssertEqual(rowTitle.voice, .name)
        XCTAssertEqual(CuratrTextStyle.body.voice, .reading)
        XCTAssertEqual(rowTitle.color, CuratrColor.text)
    }

    func testAnEntrysNameOutranksTheFieldNamesBeneathIt() {
        XCTAssertGreaterThan(CuratrTextStyle.screenTitle.size, CuratrTextStyle.rowTitle.size)
    }

    func testEveryStyleScalesWithTheDynamicTypeStyleOfItsRole() {
        XCTAssertEqual(CuratrTextStyle.screenTitle.relativeTo, .title2)
        XCTAssertEqual(CuratrTextStyle.body.relativeTo, .body)
        XCTAssertEqual(CuratrTextStyle.caption.relativeTo, .caption)
    }
}
