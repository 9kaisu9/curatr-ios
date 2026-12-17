import XCTest

/// Recent Entries' Sort & Filter (#300): the List's sheet with Recent Entries' own factors and
/// filters, narrowing to one List and sorting by Name.
final class RecentEntriesSortFilterTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testRecentEntriesNarrowToAListAndSortByName() {
        app.buttons["Recent Entries"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Recent Entries").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Gödel, Escher, Bach"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Sort and Filter"].value as? String, "")

        app.buttons["Sort and Filter"].tap()
        XCTAssertTrue(app.staticTexts["Most recently changed first"].waitForExistence(timeout: 5))

        // Sort factors fit every List: no Field, and no Distance.
        app.buttons["+ Sort By"].tap()
        for factor in ["Last changed", "Date added", "Name", "List", "Rating"] {
            XCTAssertTrue(app.buttons[factor].waitForExistence(timeout: 5), "\(factor) isn't offered as a sort")
        }
        XCTAssertFalse(app.buttons["Distance"].exists, "Distance is offered")
        app.buttons["Name"].tap()
        XCTAssertTrue(app.buttons["A to Z"].waitForExistence(timeout: 5))

        app.buttons["+ Add Filter"].tap()
        for filter in ["Lists", "Favorites", "When", "Added or changed", "Rating"] {
            XCTAssertTrue(app.buttons[filter].waitForExistence(timeout: 5), "\(filter) isn't offered as a filter")
        }
        app.buttons["Lists"].tap()
        let coffeeSpots = app.buttons["Coffee Spots"]
        XCTAssertTrue(coffeeSpots.waitForExistence(timeout: 5), "the Lists filter doesn't offer the Account's Lists")
        coffeeSpots.tap()
        CuratrUITour.screenshot("recent-entries-sort-filter")
        app.buttons["Apply"].tap()

        XCTAssertTrue(app.staticTexts["Gödel, Escher, Bach"].waitForNonExistence(timeout: 5), "the Lists filter didn't narrow")
        let names = ["Allpress Espresso", "Kaffeine", "Monmouth Coffee", "Prufrock Coffee", "The cart by the canal"]
        let rows = names.map { app.staticTexts[$0].firstMatch }
        XCTAssertTrue(rows[0].waitForExistence(timeout: 5))
        for (upper, lower) in zip(rows, rows.dropFirst()) {
            XCTAssertLessThan(upper.frame.minY, lower.frame.minY, "\(upper.label) isn't above \(lower.label)")
        }
        XCTAssertEqual(app.buttons["Sort and Filter"].value as? String, "On")
        CuratrUITour.screenshot("recent-entries-sorted-filtered")

        // Cancel leaves it as it was; clearing everything brings every List back, most recent first.
        app.buttons["Sort and Filter"].tap()
        app.buttons["Clear All"].firstMatch.tap()
        app.buttons["Cancel"].tap()
        XCTAssertFalse(app.staticTexts["Gödel, Escher, Bach"].exists, "Cancel changed Recent Entries")
        app.buttons["Sort and Filter"].tap()
        while app.buttons["Clear All"].firstMatch.exists {
            app.buttons["Clear All"].firstMatch.tap()
        }
        app.buttons["Apply"].tap()
        XCTAssertTrue(app.staticTexts["Gödel, Escher, Bach"].waitForExistence(timeout: 5), "clearing didn't bring every List back")
        XCTAssertEqual(app.buttons["Sort and Filter"].value as? String, "")
    }
}
