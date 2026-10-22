import XCTest

/// "Search this area" (#158): moving the map offers it, it narrows the map and the list alike, and
/// the area shows in Sort & Filter, where it's removed.
final class SearchThisAreaTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testSearchingAnAreaNarrowsTheListUntilItsRemoved() {
        app.openList("Coffee Spots")
        app.buttons["Show as Map"].tap()
        let kaffeine = app.buttons["Kaffeine"].firstMatch
        XCTAssertTrue(kaffeine.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Search this area"].exists, "offered before the map was moved")

        // In on Prufrock, at the middle of the pins, leaving Kaffeine off to the west.
        app.maps.firstMatch.pinch(withScale: 4, velocity: 2)
        let searchArea = app.buttons["Search this area"]
        XCTAssertTrue(searchArea.waitForExistence(timeout: 5), "moving the map didn't offer a search")
        CuratrUITour.screenshot("search-this-area")
        searchArea.tap()
        XCTAssertTrue(searchArea.waitForNonExistence(timeout: 5))

        app.buttons["Show as List"].tap()
        XCTAssertTrue(app.staticTexts["Prufrock Coffee"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Kaffeine"].exists, "the list wasn't narrowed to the area")
        XCTAssertFalse(app.staticTexts["The cart by the canal"].exists, "an Entry without a Place passed the area")
        XCTAssertEqual(app.buttons["Sort and Filter"].value as? String, "On")

        app.buttons["Sort and Filter"].tap()
        XCTAssertTrue(app.staticTexts["In this area"].waitForExistence(timeout: 5), "the area isn't shown with the filters")
        CuratrUITour.screenshot("search-this-area-filter")
        app.buttons["Remove In this area filter"].tap()
        app.buttons["Apply"].tap()
        XCTAssertTrue(app.staticTexts["Kaffeine"].waitForExistence(timeout: 5), "removing the area didn't bring the List back")
    }
}
