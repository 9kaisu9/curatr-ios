import XCTest

/// `CuratrSearchField` stands in for `.searchable` and `CuratrDatePill` for the compact
/// `DatePicker` (#155): the List searches as it did, and a Date filter's ends are set from a
/// calendar in a Curatr sheet. A Date Field picks from the same sheet (#246).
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
        let pill = app.buttons["From date"]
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

    /// Add Entry's Date Field (#246): the calendar is the filter's, and only Done sets a day.
    func testADateFieldOnAddEntry() {
        app.openList("Coffee Spots")
        app.buttons["Add Entry"].tap()
        let pill = app.buttons["DateFieldPill"]
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        XCTAssertEqual(pill.label, "Set a date")
        CuratrUITour.screenshot("date-field-empty")

        pill.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "the Date Field didn't open its calendar")
        XCTAssertTrue(app.datePickers.firstMatch.exists)
        XCTAssertFalse(app.buttons["Clear"].exists, "Clear shows with nothing to clear")
        CuratrUITour.screenshot("date-field-calendar")

        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertEqual(pill.label, "Set a date", "closing the calendar set a date")

        pill.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertNotEqual(pill.label, "Set a date", "Done didn't set the day")
        XCTAssertTrue(app.buttons["Record a Voice Entry"].exists, "Done closed Add Entry too")
    }

    /// Edit mode's Date Field (#246): a day browsed to and closed on isn't kept, a day Done on is,
    /// to the day, and a set date can be emptied.
    func testADateFieldInEditMode() {
        app.openList("Coffee Spots")
        app.buttons.containing(.staticText, identifier: "Prufrock Coffee").firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Prufrock Coffee").waitForExistence(timeout: 5))
        app.editEntry()
        let pill = app.buttons["DateFieldPill"]
        XCTAssertTrue(pill.waitForExistence(timeout: 5))
        XCTAssertTrue(pill.label.contains("21"), "the stored day shows as another: \(pill.label)")

        pill.tap()
        let tenth = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "September 10")).firstMatch
        XCTAssertTrue(tenth.waitForExistence(timeout: 5), "the calendar didn't open on the stored month")
        CuratrUITour.screenshot("date-field-calendar-set")
        tenth.tap()
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(tenth.waitForNonExistence(timeout: 5))
        XCTAssertTrue(pill.label.contains("21"), "closing the calendar kept the day browsed to")

        pill.tap()
        XCTAssertTrue(tenth.waitForExistence(timeout: 5))
        tenth.tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(tenth.waitForNonExistence(timeout: 5))
        XCTAssertTrue(pill.label.contains("10"), "Done set another day: \(pill.label)")

        pill.tap()
        let clear = app.buttons["Clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "a set date doesn't offer Clear")
        clear.tap()
        XCTAssertTrue(clear.waitForNonExistence(timeout: 5))
        XCTAssertEqual(pill.label, "Set a date", "Clear didn't empty the Field")

        app.buttons["Save"].tap()
        XCTAssertTrue(app.navBarTitle("Prufrock Coffee").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["—"].waitForExistence(timeout: 5), "the cleared date came back on saving")
    }
}
