import XCTest

/// `CuratrSearchField` stands in for `.searchable` and `CuratrDatePill` for the compact
/// `DatePicker` (#155): the List searches as it did, and a Date filter's ends are set from a
/// calendar in a Curatr sheet.
final class CuratrSearchAndDateTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testSearchingAList() {
        app.openList("Books I've Read")
        let search = app.textFields["Search by Name"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let remains = app.staticTexts["The Remains of the Day"]
        let godel = app.staticTexts["Gödel, Escher, Bach"]
        XCTAssertTrue(remains.exists && godel.exists)

        search.tap()
        search.typeText("remains")
        XCTAssertTrue(godel.waitForNonExistence(timeout: 5), "search didn't narrow the Entries")
        XCTAssertTrue(remains.exists)
        CuratrUITour.screenshot("list-search")

        search.typeText("\n")
        app.buttons["Clear search"].tap()
        XCTAssertTrue(godel.waitForExistence(timeout: 5), "clearing didn't bring the Entries back")
        XCTAssertFalse(app.buttons["Clear search"].exists, "Clear shows with nothing to clear")
    }

    func testSearchingByPlaceName() {
        app.openList("Coffee Spots")
        let search = app.textFields["Search by Name or Place"]
        XCTAssertTrue(search.waitForExistence(timeout: 5), "a List with Places doesn't offer Place search")
        search.tap()
        search.typeText("nowhere")
        XCTAssertTrue(app.staticTexts["Prufrock Coffee"].waitForNonExistence(timeout: 5))
    }

    func testADateFilterEnd() {
        app.openList("Coffee Spots")
        app.buttons["Sort and Filter"].tap()
        app.buttons["+ Add Filter"].tap()
        app.buttons["Visited"].tap()

        app.buttons["From"].firstMatch.tap()
        let pill = app.buttons.matching(NSPredicate(format: "label == 'From' AND value != ''")).firstMatch
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "ticking From didn't show its date")
        CuratrUITour.screenshot("date-filter-pills")
        pill.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "the date pill didn't open its calendar")
        XCTAssertTrue(app.datePickers.firstMatch.exists)
        CuratrUITour.screenshot("date-pill-calendar")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Sort & Filter"].exists, "Done closed Sort & Filter too")
    }
}
