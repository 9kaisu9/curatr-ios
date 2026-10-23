import XCTest

/// Favorites (#192): marking one while adding an Entry and from the menu while viewing one, the mark
/// in the List's rows, narrowing the List to Favorites only, and the map following that filter.
final class FavoriteTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testFavoritesAreMarkedFilteredAndMapped() {
        app.openList("Coffee Spots")

        // While adding an Entry.
        app.buttons["Add Entry"].tap()
        let name = app.textFields["e.g. Padella"]
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.tap()
        name.typeText("Bar Italia")
        let addToggle = app.switches["FavoriteToggle"]
        XCTAssertTrue(addToggle.exists, "Add Entry has no Favorite toggle")
        addToggle.tap()
        XCTAssertEqual(addToggle.value as? String, "1", "the toggle didn't turn on")
        CuratrUITour.screenshot("favorite-add-entry")
        app.buttons["Save"].tap()

        XCTAssertTrue(row("Bar Italia").waitForExistence(timeout: 5))
        XCTAssertTrue(badge(in: "Bar Italia").exists, "a Favorite added as one isn't marked in the List")
        XCTAssertFalse(badge(in: "Kaffeine").exists, "an Entry that isn't a Favorite is marked")

        // From the "⋯" menu, while only viewing an Entry.
        row("Monmouth Coffee").tap()
        XCTAssertTrue(app.navBarTitle("Monmouth Coffee").waitForExistence(timeout: 5))
        XCTAssertFalse(app.images["FavoriteBadge"].exists)
        app.buttons["More"].tap()
        app.buttons["Favorite"].tap()
        XCTAssertTrue(app.images["FavoriteBadge"].waitForExistence(timeout: 2), "Favorite didn't mark it at once")
        XCTAssertTrue(app.buttons["Edit"].exists, "Favorite entered edit mode")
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
        XCTAssertTrue(app.staticTexts["Bar Italia"].exists)
        XCTAssertTrue(app.staticTexts["Monmouth Coffee"].exists)
        XCTAssertEqual(app.buttons["Sort and Filter"].value as? String, "On")

        // And the map follows it.
        app.buttons["Show as Map"].tap()
        let pin = app.buttons["Monmouth Coffee, Favorite"].firstMatch
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "the Favorite's pin isn't marked")
        XCTAssertFalse(app.buttons["Kaffeine"].exists, "the map didn't follow the filter")
        XCTAssertTrue(app.buttons["1 Entry has no Place"].exists, "Bar Italia, with no Place, isn't counted")
        CuratrUITour.screenshot("favorite-map")
    }

    private func row(_ name: String) -> XCUIElement {
        app.buttons.containing(.staticText, identifier: name).firstMatch
    }

    private func badge(in rowName: String) -> XCUIElement {
        row(rowName).images["FavoriteBadge"]
    }
}
