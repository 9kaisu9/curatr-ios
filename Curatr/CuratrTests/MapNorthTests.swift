import MapKit
import SwiftUI
import XCTest
@testable import Curatr

/// #170: the Curatr compass over Pick on map — shown only while the map is turned away from north,
/// and turning it back.
final class MapNorthTests: XCTestCase {
    func testNorthUpIsNotRotated() {
        XCTAssertFalse(MapNorth.isRotated(heading: 0))
    }

    func testAHairEitherSideOfNorthIsNotRotated() {
        XCTAssertFalse(MapNorth.isRotated(heading: 0.4))
        XCTAssertFalse(MapNorth.isRotated(heading: 359.6))
    }

    func testTurnedAwayFromNorthIsRotated() {
        XCTAssertTrue(MapNorth.isRotated(heading: 2))
        XCTAssertTrue(MapNorth.isRotated(heading: 90))
        XCTAssertTrue(MapNorth.isRotated(heading: 358))
    }

    func testNorthUpKeepsWhereTheMapIsAndOnlyTurnsIt() {
        let soho = CLLocationCoordinate2D(latitude: 51.513, longitude: -0.136)
        let turned = MapCamera(centerCoordinate: soho, distance: 1200, heading: 135, pitch: 30)

        let northUp = MapNorth.northUp(turned)

        XCTAssertEqual(northUp.heading, 0)
        XCTAssertEqual(northUp.centerCoordinate.latitude, 51.513, accuracy: 0.000_001)
        XCTAssertEqual(northUp.centerCoordinate.longitude, -0.136, accuracy: 0.000_001)
        XCTAssertEqual(northUp.distance, 1200, accuracy: 0.001)
        XCTAssertEqual(northUp.pitch, 30, accuracy: 0.001)
    }
}
