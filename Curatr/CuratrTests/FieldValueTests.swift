import XCTest
@testable import Curatr

final class FieldValueTests: XCTestCase {
    private let light = FieldOptionDraft(name: "Light")
    private let medium = FieldOptionDraft(name: "Medium", retired: true)
    private let dark = FieldOptionDraft(name: "Dark")

    private func field(_ type: FieldType) -> FieldDraft {
        FieldDraft(name: "Roast", type: type, options: [light, medium, dark], position: 0)
    }

    func testChosenOptionsOfAMultiSelectKeepTheirOrderAndRetiredOnes() {
        let value = FieldValue.multiSelect([dark.id, medium.id])

        XCTAssertEqual(value.chosenOptions(in: field(.multiSelect)).map(\.name), ["Dark", "Medium"])
    }

    func testChosenOptionOfASingleSelectIsItsOne() {
        let value = FieldValue.singleSelect(medium.id)

        XCTAssertEqual(value.chosenOptions(in: field(.singleSelect)).map(\.name), ["Medium"])
    }

    func testAnOptionTheFieldNoLongerHasIsLeftOut() {
        let value = FieldValue.multiSelect([UUID(), light.id])

        XCTAssertEqual(value.chosenOptions(in: field(.multiSelect)).map(\.name), ["Light"])
        XCTAssertEqual(value.displayText(in: field(.multiSelect)), "Light")
    }
}
