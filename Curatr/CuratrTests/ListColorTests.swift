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

    func testEveryPresetNameReadsAsItsColour() {
        for preset in ListColor.presets {
            XCTAssertEqual(ListColor(presetName: preset.name), preset.color)
        }
        XCTAssertNil(ListColor(presetName: "hologram"))
    }
}
