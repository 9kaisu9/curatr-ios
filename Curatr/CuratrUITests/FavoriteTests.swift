import XCTest

/// Favorites (#192): marking one with one tap while viewing it (never while adding it), the mark
/// in the List's rows, narrowing the List to Favorites only, and the map following that filter.
final class FavoriteTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testFavoritesAreMarkedFilteredAndMapped() {
        app.openList("Coffee Spots")

        // Add Entry has no mark: it's set only from the Entry's own screen.
        app.buttons["Add Entry"].tap()
        XCTAssertTrue(app.textFields["e.g. Padella"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["FavoriteToggle"].exists, "Add Entry offers the Favorite mark")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(row("Monmouth Coffee").waitForExistence(timeout: 5))
        XCTAssertFalse(badge(in: "Kaffeine").exists, "an Entry that isn't a Favorite is marked")

        // With one tap on the nav bar's heart, while only viewing an Entry.
        row("Monmouth Coffee").tap()
        XCTAssertTrue(app.navBarTitle("Monmouth Coffee").waitForExistence(timeout: 5))
        let viewToggle = app.switches["FavoriteToggle"]
        XCTAssertEqual(viewToggle.value as? String, "0")
        viewToggle.tap()
        XCTAssertEqual(viewToggle.value as? String, "1", "the tap didn't mark it at once")
        XCTAssertFalse(app.navBarTitle("Edit Entry").exists, "the tap entered edit mode")
        CuratrUITour.screenshot("favorite-entry-view")
        app.swipeBack()

        XCTAssertTrue(app.navBarTitle("Coffee Spots").waitForExistence(timeout: 5))
        XCTAssertTrue(badge(in: "Monmouth Coffee").waitForExistence(timeout: 5), "the tap's mark isn't in the List")
        CuratrUITour.screenshot("favorite-list")

        // Favorites only.
        app.buttons["Sort and Filter"].tap()
        app.buttons["+ Add Filter"].tap()
        let favorites = app.buttons["Favorites"]
        XCTAssertTrue(favorites.waitForExistence(timeout: 5), "Favorites isn't offered as a filter")
        favorites.tap()
        CuratrUITour.screenshot("favorite-filter")
        app.buttons["Apply"].tap()

        XCTAssertTrue(app.staticTexts["Kaffeine"].waitForNonExistence(timeout: 5), "the filter didn't narrow the List")
        XCTAssertTrue(app.staticTexts["Monmouth Coffee"].exists)
        XCTAssertEqual(app.buttons["Sort and Filter"].value as? String, "On")
        CuratrUITour.screenshot("favorite-filter-on")

        // And the map follows it.
        app.buttons["Show as Map"].tap()
        let pin = app.buttons["Monmouth Coffee, Favorite"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "the Favorite's pin isn't marked")
        XCTAssertFalse(app.buttons["Kaffeine"].exists, "the map didn't follow the filter")
        CuratrUITour.screenshot("favorite-map")
    }

    private func row(_ name: String) -> XCUIElement {
        app.buttons.containing(.staticText, identifier: name).firstMatch
    }

    private func badge(in rowName: String) -> XCUIElement {
        row(rowName).images["FavoriteBadge"]
    }
}
