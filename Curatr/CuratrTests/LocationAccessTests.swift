import CoreLocation
import XCTest
@testable import Curatr

/// #135: how the Place picker reads the phone's location permission. Asking iOS, and what it
/// answers, is left to the device.
final class LocationAccessTests: XCTestCase {
    func testNotYetAskedIsUndecided() {
        XCTAssertEqual(LocationAccess(.notDetermined), .undecided)
    }

    func testWhileUsingOrAlwaysIsAllowed() {
        XCTAssertEqual(LocationAccess(.authorizedWhenInUse), .allowed)
        XCTAssertEqual(LocationAccess(.authorizedAlways), .allowed)
    }

    func testDeniedOrRestrictedIsRefused() {
        XCTAssertEqual(LocationAccess(.denied), .refused)
        XCTAssertEqual(LocationAccess(.restricted), .refused)
    }
}
