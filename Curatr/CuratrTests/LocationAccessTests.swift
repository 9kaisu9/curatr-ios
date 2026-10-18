import CoreLocation
import XCTest
@testable import Curatr

/// #135: how the Place picker reads the phone's location permission, and the order it lists
/// nearby places in. Asking iOS, and what it answers, is left to the device.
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

    func testNearbyPlacesAreListedClosestFirstAndCapped() {
        let here = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1)
        let far = Place(latitude: 51.6, longitude: -0.1, name: "Far", address: nil)
        let near = Place(latitude: 51.5005, longitude: -0.1, name: "Near", address: nil)
        let middle = Place(latitude: 51.51, longitude: -0.1, name: "Middle", address: nil)

        XCTAssertEqual(Place.nearby([far, near, middle], to: here, limit: 2).map(\.name), ["Near", "Middle"])
    }

    func testNearbyPlacesLeaveOutRepeats() {
        let here = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.1)
        let padella = Place(latitude: 51.5005, longitude: -0.1, name: "Padella", address: "6 Southwark St")

        XCTAssertEqual(Place.nearby([padella, padella], to: here, limit: 10), [padella])
    }
}
