import XCTest
@testable import Curatr

final class ListColorTests: XCTestCase {
    func testReadsAHexCodeWithOrWithoutItsHashInAnyCase() {
        XCTAssertEqual(ListColor(hex: "#ccb05c")?.hex, "#CCB05C")
        XCTAssertEqual(ListColor(hex: " CCB05C ")?.hex, "#CCB05C")
    }

    func testRejectsAnythingButSixHexDigits() {
        XCTAssertNil(ListColor(hex: "#FFF"))
        XCTAssertNil(ListColor(hex: "#GGGGGG"))
        XCTAssertNil(ListColor(hex: "#1234567"))
        XCTAssertNil(ListColor(hex: ""))
    }

    /// A bare name always means the preset as it was when names were stored.
    func testAStoredNameReadsAsTheOldPresetItNamed() {
        XCTAssertEqual(ListColor(stored: "yellow")?.hex, "#94CC5C")
        XCTAssertEqual(ListColor(stored: "white"), .white)
        XCTAssertNil(ListColor(stored: "hologram"))
    }

    /// The picker marks the preset a stored colour draws as, and names it.
    func testAnOldPresetIsNamedAfterTheOneItDrawsAs() {
        XCTAssertEqual(ListColor(stored: "orange")?.accessibilityName, "Yellow")
        XCTAssertEqual(ListColor.orange.accessibilityName, "Orange")
        XCTAssertEqual(ListColor(stored: "#1B2A49")?.accessibilityName, "#1B2A49")
    }
}
