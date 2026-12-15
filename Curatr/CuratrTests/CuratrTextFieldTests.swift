import XCTest
@testable import Curatr

/// A wrapping text field grows over more lines but keeps its value on one.
final class CuratrTextFieldTests: XCTestCase {
    func testAValueWithoutLineBreaksIsLeftAlone() {
        XCTAssertEqual(CuratrTextField.singleLine("Flat whites worth the detour"), "Flat whites worth the detour")
    }

    /// Return at the end, which finishes typing, leaves no trace.
    func testATrailingReturnIsDropped() {
        XCTAssertEqual(CuratrTextField.singleLine("Padella\n"), "Padella")
    }

    /// Line breaks pasted in become single spaces.
    func testPastedLineBreaksBecomeSpaces() {
        XCTAssertEqual(CuratrTextField.singleLine("Borough\n\nMarket\r\nLondon"), "Borough Market London")
    }
}
