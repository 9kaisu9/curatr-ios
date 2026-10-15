import SwiftUI
import XCTest
@testable import Curatr

final class CuratrTextStyleTests: XCTestCase {
    func testTitlesStepDownFromScreenToModalToSection() {
        XCTAssertGreaterThan(CuratrTextStyle.screenTitle.size, CuratrTextStyle.modalTitle.size)
        XCTAssertGreaterThan(CuratrTextStyle.modalTitle.size, CuratrTextStyle.sectionTitle.size)
        XCTAssertGreaterThan(CuratrTextStyle.sectionTitle.size, CuratrTextStyle.body.size)
    }

    func testBodyOutranksSecondaryWhichOutranksCaption() {
        XCTAssertGreaterThan(CuratrTextStyle.body.size, CuratrTextStyle.secondary.size)
        XCTAssertGreaterThan(CuratrTextStyle.secondary.size, CuratrTextStyle.caption.size)
    }

    /// The Field name is an eyebrow: small, bold, grey and spaced-out capitals, so it reads as a
    /// label without competing with the value beneath it.
    func testAFieldNameIsASmallBoldUppercaseEyebrowOverTheValue() {
        let name = CuratrTextStyle.fieldName
        XCTAssertLessThan(name.size, CuratrTextStyle.body.size)
        XCTAssertTrue(name.bold)
        XCTAssertTrue(name.uppercased)
        XCTAssertGreaterThan(name.tracking, 0)
        XCTAssertEqual(name.color, CuratrColor.gray)
    }

    func testOnlyTheFieldNameIsUppercased() {
        let uppercased = CuratrTextStyle.allCases.filter(\.uppercased)
        XCTAssertEqual(uppercased, [.fieldName])
    }

    func testEveryStyleScalesWithTheDynamicTypeStyleOfItsRole() {
        XCTAssertEqual(CuratrTextStyle.screenTitle.relativeTo, .title2)
        XCTAssertEqual(CuratrTextStyle.body.relativeTo, .body)
        XCTAssertEqual(CuratrTextStyle.fieldName.relativeTo, .caption)
    }
}
