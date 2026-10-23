import XCTest

/// #170: Pick on map's own controls are Curatr circles over the map, never MapKit's glass location
/// button and compass (ADR-0012). The compass shows only while the map is turned away from north.
final class PinDropControlsTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testTheCompassShowsWhileTurnedAndTurnsTheMapBackToNorth() {
        openPickOnMap()
        let myLocation = app.buttons["My location"]
        let resetToNorth = app.buttons["Reset to north"]
        XCTAssertTrue(myLocation.waitForExistence(timeout: 5), "no My location circle")
        XCTAssertFalse(resetToNorth.exists, "the compass shows on a map facing north")

        // Zoomed out as far as a whole country, MapKit turns the map straight back to north.
        let map = app.maps.firstMatch
        map.pinch(withScale: 8, velocity: 4)
        map.rotate(.pi / 2, withVelocity: 4)
        XCTAssertTrue(resetToNorth.waitForExistence(timeout: 5), "turning the map didn't show the compass")
        CuratrUITour.screenshot("pin-drop-turned")

        resetToNorth.tap()
        XCTAssertTrue(resetToNorth.waitForNonExistence(timeout: 5), "the compass didn't turn the map back to north")

        myLocation.tap()
        XCTAssertTrue(app.navBarTitle("Pick on map").exists, "My location left Pick on map")
    }

    private func openPickOnMap() {
        app.openList("Coffee Spots")
        app.buttons["Add Entry"].tap()
        app.buttons["Choose a Place"].firstMatch.tap()
        CuratrUITour.allowLocationIfAsked()
        let pickOnMap = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Pick it on the map'")).firstMatch
        XCTAssertTrue(pickOnMap.waitForExistence(timeout: 5))
        pickOnMap.tap()
        XCTAssertTrue(app.navBarTitle("Pick on map").waitForExistence(timeout: 5))
    }
}
