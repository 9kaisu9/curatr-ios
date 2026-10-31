import XCTest

/// `CuratrMenu` stands in for every glass `Menu` and the List card's `contextMenu` (#152): each
/// opens, closes on a tap outside without doing anything, and runs the chosen row's action.
final class CuratrMenuTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = CuratrUITour.launchSignedIn()
    }

    func testEntryMoreMenu() {
        app.openList("Books I've Read")
        app.buttons.containing(.staticText, identifier: "The Remains of the Day").firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("The Remains of the Day").waitForExistence(timeout: 5))

        app.buttons["More"].tap()
        let report = app.buttons["Report Entry"]
        XCTAssertTrue(report.waitForExistence(timeout: 5))
        CuratrUITour.screenshot("entry-more-menu")
        app.tapOutside()
        XCTAssertTrue(report.waitForNonExistence(timeout: 5), "a tap outside left the menu open")
        XCTAssertTrue(app.navBarTitle("The Remains of the Day").exists, "a tap outside did something")

        app.buttons["More"].tap()
        report.tap()
        XCTAssertTrue(app.staticTexts["Report"].waitForExistence(timeout: 5), "Report Entry didn't open Report")
    }

    func testListCardLongPress() {
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))
        let card = app.listCard("Books I've Read")

        card.press(forDuration: 1)
        let share = app.buttons["Share List"]
        XCTAssertTrue(share.waitForExistence(timeout: 5), "long-press didn't open the card's menu")
        XCTAssertTrue(app.buttons["Edit List"].exists)
        XCTAssertTrue(app.buttons["Delete List"].exists)
        CuratrUITour.screenshot("list-card-menu")
        XCTAssertTrue(app.navBarTitle("Lists").exists, "long-press also opened the List")

        app.tapOutside()
        XCTAssertTrue(share.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.navBarTitle("Lists").exists, "a tap outside opened the List")

        card.press(forDuration: 1)
        share.tap()
        XCTAssertTrue(app.staticTexts["Share List"].waitForExistence(timeout: 5), "Share List didn't open sharing")
        app.buttons["Close"].firstMatch.tap()

        card.tap()
        XCTAssertTrue(app.navBarTitle("Books I've Read").waitForExistence(timeout: 5), "a tap no longer opens the List")
    }

    /// Add Entry straight from a card's long-press: the List opens with Add Entry over it, and
    /// closing Add Entry leaves the List showing.
    func testListCardLongPressAddsAnEntry() {
        app.buttons["Lists"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Lists").waitForExistence(timeout: 5))

        app.listCard("Books I've Read").press(forDuration: 1)
        let addEntry = app.buttons["Add Entry"]
        XCTAssertTrue(addEntry.waitForExistence(timeout: 5), "the card's menu doesn't offer Add Entry")
        addEntry.tap()

        XCTAssertTrue(app.staticTexts["Add Entry"].waitForExistence(timeout: 5), "Add Entry didn't open")
        CuratrUITour.screenshot("list-card-add-entry")
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(app.navBarTitle("Books I've Read").waitForExistence(timeout: 5), "Add Entry wasn't over its List")
    }

    func testSortAndFilterMenus() {
        app.openList("Books I've Read")
        app.buttons["Sort and Filter"].tap()

        let sortBy = app.buttons["+ Sort By"]
        XCTAssertTrue(sortBy.waitForExistence(timeout: 5))
        sortBy.tap()
        let rating = app.buttons["Rating"]
        XCTAssertTrue(rating.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Name"].exists)
        XCTAssertTrue(app.buttons["Date added"].exists)
        CuratrUITour.screenshot("sort-by-menu")
        rating.tap()
        XCTAssertTrue(app.buttons["+ Then By"].waitForExistence(timeout: 5), "choosing Rating added no sort")
        XCTAssertTrue(app.buttons["Remove Rating from sort"].exists)

        let addFilter = app.buttons["+ Add Filter"]
        addFilter.tap()
        let genre = app.buttons["Genre"]
        XCTAssertTrue(genre.waitForExistence(timeout: 5))
        // Its row moved down when the sort was added; the menu still opens beneath it.
        XCTAssertGreaterThan(app.buttons["Rating"].frame.minY, addFilter.frame.maxY, "the menu opened over its trigger")
        CuratrUITour.screenshot("add-filter-menu")
        app.tapOutside()
        XCTAssertTrue(genre.waitForNonExistence(timeout: 5))
    }
}
