import SwiftUI
import XCTest
@testable import Curatr

final class CuratrSheetGrabberTests: XCTestCase {
    func testAFullHeightSheetHasNoGrabber() {
        XCTAssertFalse(CuratrSheetGrabber.shows(for: [.large]))
    }

    /// One partial height is still a partial-height sheet: it gets the grabber too.
    func testASheetAtOnePartialHeightHasTheGrabber() {
        XCTAssertTrue(CuratrSheetGrabber.shows(for: [.medium]))
        XCTAssertTrue(CuratrSheetGrabber.shows(for: [.fraction(0.7)]))
    }

    func testASheetThatResizesHasTheGrabber() {
        XCTAssertTrue(CuratrSheetGrabber.shows(for: [.medium, .large]))
        XCTAssertTrue(CuratrSheetGrabber.shows(for: [.fraction(0.7), .large]))
    }
}
