import XCTest
@testable import Curatr

final class BoundedDecimalTests: XCTestCase {
    func testAChangedValueIsClampedToTheBounds() {
        XCTAssertEqual(BoundedDecimal.committing(9, over: 2, lowerBound: 1, upperBound: 4, fractionLength: nil), 4)
        XCTAssertEqual(BoundedDecimal.committing(0, over: 2, lowerBound: 1, upperBound: 4, fractionLength: nil), 1)
    }

    func testAnUnboundedValueIsTakenAsTyped() {
        XCTAssertEqual(BoundedDecimal.committing(150, over: nil, lowerBound: nil, upperBound: nil, fractionLength: nil), 150)
    }

    func testAChangedValueIsRoundedToTheFractionLength() {
        XCTAssertEqual(BoundedDecimal.committing(7.46, over: nil, lowerBound: 0, upperBound: 10, fractionLength: 1), 7.5)
    }

    func testClearingAValueLeavesItUnset() {
        XCTAssertNil(BoundedDecimal.committing(nil, over: 150, lowerBound: 1, upperBound: 4, fractionLength: nil))
    }

    func testRecommittingAStoredOutOfRangeValueLeavesItUntouched() {
        // ADR-0002: bounds narrowed after this value was stored apply only to values being changed.
        XCTAssertEqual(BoundedDecimal.committing(150, over: 150, lowerBound: 1, upperBound: 4, fractionLength: nil), 150)
    }
}
