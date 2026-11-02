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

    /// A label — a Field's name, or a form's — is an eyebrow: small, bold, grey and spaced-out
    /// capitals, so it reads as a label without competing with the value or input beneath it.
    func testALabelIsASmallBoldUppercaseEyebrowOverItsValue() {
        let name = CuratrTextStyle.label
        XCTAssertLessThan(name.size, CuratrTextStyle.body.size)
        XCTAssertTrue(name.bold)
        XCTAssertTrue(name.uppercased)
        XCTAssertGreaterThan(name.tracking, 0)
        XCTAssertEqual(name.color, CuratrColor.secondaryText)
    }

    func testOnlyALabelIsUppercased() {
        let uppercased = CuratrTextStyle.allCases.filter(\.uppercased)
        XCTAssertEqual(uppercased, [.label])
    }

    func testEveryStyleScalesWithTheDynamicTypeStyleOfItsRole() {
        XCTAssertEqual(CuratrTextStyle.screenTitle.relativeTo, .title2)
        XCTAssertEqual(CuratrTextStyle.body.relativeTo, .body)
        XCTAssertEqual(CuratrTextStyle.label.relativeTo, .caption)
    }
}
